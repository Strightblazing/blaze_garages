-- Owner tools: where are my vehicles, transfer between garages, rename, give to a nearby player. Plus /garagecheck.

local function stateText(row, hold)
    if row.state == BG.State.GARAGED then return 'stored' end
    if row.state == BG.State.IMPOUNDED then return hold and 'impounded' or 'depot' end
    return Vehicles.entityOf(row.id) and 'out' or 'depot'
end

lib.callback.register('blaze_garages:myCars', function(src)
    local pd = Access.data(src)
    if not pd then return {} end
    local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE citizenid = ?'):format(DB.VEH_COLS), { pd.citizenid }) or {}
    local ids = {}
    for _, r in ipairs(rows) do ids[#ids + 1] = r.id end
    local holds = {}
    if #ids > 0 then
        for _, h in ipairs(MySQL.query.await(('SELECT vehicle_id, reason, release_at FROM blaze_garages_impounds WHERE vehicle_id IN (%s)'):format(('?,'):rep(#ids):sub(1, -2)), ids) or {}) do
            holds[h.vehicle_id] = h
        end
    end
    local list = {}
    for _, r in ipairs(rows) do
        local e = Vehicles.entry(r, false)
        e.status = stateText(r, holds[r.id])
        e.vehicleType = BG.modelGarageType(r.vehicle)
        if e.status == 'depot' or e.status == 'impounded' then
            local d = Garages.get(Garages.depotFor(e.vehicleType))
            e.garageLabel = d and d.label or e.garageLabel
            e.garage = d and d.id or e.garage
        end
        if holds[r.id] then e.impound = { reason = holds[r.id].reason, releaseIn = holds[r.id].release_at and math.max(0, holds[r.id].release_at - os.time()) or 0 } end
        list[#list + 1] = e
    end
    table.sort(list, function(a, b) return (a.nickname or a.label) < (b.nickname or b.label) end)
    return list
end)

--- Public garages a stored car can move to (same vehicle type)
lib.callback.register('blaze_garages:transferTargets', function(src, id)
    local row = DB.vehicle(tonumber(id) or 0)
    local pd = Access.data(src)
    if not row or row.citizenid ~= pd.citizenid then return {} end
    local vtype = BG.modelGarageType(row.vehicle)
    local out = {}
    for gid, g in pairs(Garages.list) do
        if g.type == 'public' and g.enabled and g.vehicleType == vtype and gid ~= row.garage then
            out[#out + 1] = { id = gid, label = g.label }
        end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out, Config.Prices.transfer or 0
end)

lib.callback.register('blaze_garages:transfer', function(src, id, target)
    if not Config.Transfer then return false end
    id = tonumber(id)
    local g = Garages.get(target)
    local pd = Access.data(src)
    if not id or not g or g.type ~= 'public' or not g.enabled then return false end
    if not Vehicles.lock(id) then return false end
    local ok, res = pcall(function()
        local row = DB.vehicle(id)
        if not row or row.citizenid ~= pd.citizenid or row.job_owner then Vehicles.notify(src, 'not_yours') return false end
        if row.state ~= BG.State.GARAGED then Vehicles.notify(src, 'must_be_stored') return false end
        if BG.modelGarageType(row.vehicle) ~= g.vehicleType then Vehicles.notify(src, 'wrong_type') return false end
        local fee = Config.Prices.transfer or 0
        if fee > 0 and not Money.charge(src, fee, 'garage-transfer') then Vehicles.notify(src, 'no_money', 'error', BG.money(fee)) return false end
        if fee > 0 then Money.deposit(Config.Society.transfer, fee, 'Garage transfer', BG.trimPlate(row.plate), BG.name(src)) end
        MySQL.update.await('UPDATE player_vehicles SET garage = ? WHERE id = ? AND state = 1', { g.id, id })
        BG.log('transfer', { vehicleId = id, plate = row.plate, citizenid = row.citizenid, actor = src, details = ('%s -> %s'):format(row.garage, g.id) })
        Vehicles.notify(src, 'transferred', 'success', g.label)
        return true
    end)
    Vehicles.unlock(id)
    return ok and res
end)

lib.callback.register('blaze_garages:rename', function(src, id, name)
    if not Config.Rename then return false end
    local pd = Access.data(src)
    name = tostring(name or ''):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, Config.RenameMaxLength or 24)
    local changed = MySQL.update.await('UPDATE player_vehicles SET nickname = ? WHERE id = ? AND citizenid = ?',
        { name ~= '' and name or nil, tonumber(id), pd.citizenid })
    return changed == 1
end)

---------------------------------------------------------------------------------------------------
-- Give / sell to a nearby player
---------------------------------------------------------------------------------------------------
--- Players within `range` metres of src
function BG.nearbyPlayers(src, range)
    local me = GetEntityCoords(GetPlayerPed(src))
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src then
            local ped = GetPlayerPed(id)
            if ped ~= 0 and #(GetEntityCoords(ped) - me) <= (range or 5.0) then
                local p = exports.qbx_core:GetPlayer(id)
                if p then
                    local c = p.PlayerData.charinfo or {}
                    out[#out + 1] = { id = id, name = ('%s %s'):format(c.firstname or '?', c.lastname or '?') }
                end
            end
        end
    end
    return out
end

lib.callback.register('blaze_garages:nearby', function(src) return BG.nearbyPlayers(src, 5.0) end)

--- Ask another player a yes/no question; false after `timeout` ms with no answer
function BG.ask(target, data, timeout)
    local p = promise.new()
    lib.callback('blaze_garages:client:ask', target, function(answer) p:resolve(answer == true) end, data)
    SetTimeout(timeout or 30000, function() if p.state == 0 then p:resolve(false) end end)
    return Citizen.Await(p)
end

lib.callback.register('blaze_garages:give', function(src, id, target)
    if not Config.GiveVehicle then return false end
    id, target = tonumber(id), tonumber(target)
    local pd = Access.data(src)
    local near = false
    for _, p in ipairs(BG.nearbyPlayers(src, 5.0)) do if p.id == target then near = true break end end
    if not near then Vehicles.notify(src, 'too_far') return false end
    local tp = Access.data(target)
    if not id or not tp or not Vehicles.lock(id) then return false end
    local ok, res = pcall(function()
        local row = DB.vehicle(id)
        if not row or row.citizenid ~= pd.citizenid or row.job_owner then Vehicles.notify(src, 'not_yours') return false end
        if row.state ~= BG.State.GARAGED then Vehicles.notify(src, 'must_be_stored') return false end
        local accepted = BG.ask(target, { header = T('give_header'), content = T('give_offer', BG.name(src), BG.vehicleLabel(row.vehicle), BG.trimPlate(row.plate)) })
        if not accepted then Vehicles.notify(src, 'declined') return false end
        local changed = MySQL.update.await('UPDATE player_vehicles SET citizenid = ?, license = ? WHERE id = ? AND citizenid = ? AND state = 1',
            { tp.citizenid, tp.license, id, pd.citizenid })
        if changed ~= 1 then return false end
        BG.log('give', { vehicleId = id, plate = row.plate, citizenid = tp.citizenid, actor = src, details = 'to ' .. BG.name(target) })
        Vehicles.notify(src, 'gave', 'success', BG.name(target))
        Vehicles.notify(target, 'received', 'success', BG.vehicleLabel(row.vehicle), BG.trimPlate(row.plate))
        return true
    end)
    Vehicles.unlock(id)
    return ok and res
end)

---------------------------------------------------------------------------------------------------
-- /garagecheck <plate> (admins)
---------------------------------------------------------------------------------------------------
lib.addCommand(Config.Commands.check, {
    help = 'Blaze Garages: look up a vehicle by plate and fix a stuck state',
    params = { { name = 'plate', type = 'string', help = 'Plate (real or fake)' } },
}, function(src, args)
    if not Access.isAdmin(src) then Vehicles.notify(src, 'no_access') return end
    local plate = BG.trimPlate(args.plate):upper()
    local row = MySQL.single.await(('SELECT %s FROM player_vehicles WHERE plate = ? OR fakeplate = ? LIMIT 1'):format(DB.VEH_COLS), { plate, plate })
    if not row then Vehicles.notify(src, 'plate_not_found', 'error', plate) return end
    local hold = MySQL.single.await('SELECT reason, release_at, officer FROM blaze_garages_impounds WHERE vehicle_id = ?', { row.id })
    local e = Vehicles.entry(row, false)
    e.status = stateText(row, hold)
    e.inWorld = Vehicles.entityOf(row.id) ~= nil
    e.hold = hold
    TriggerClientEvent('blaze_garages:client:check', src, e)
end)

lib.callback.register('blaze_garages:adminFix', function(src, id, action)
    if not Access.isAdmin(src) then return false end
    id = tonumber(id)
    local row = id and DB.vehicle(id)
    if not row then return false end
    if Vehicles.entityOf(id) and action ~= 'clearhold' then Vehicles.notify(src, 'still_in_world') return false end
    if action == 'store' then
        local g = Garages.get(row.garage)
        local garage = (g and g.type ~= 'depot') and row.garage or Garages.fallbackFor(BG.modelGarageType(row.vehicle))
        MySQL.update.await('UPDATE player_vehicles SET state = 1, garage = ?, depotprice = 0 WHERE id = ?', { garage, id })
        MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { id })
    elseif action == 'depot' then
        MySQL.update.await('UPDATE player_vehicles SET state = 2 WHERE id = ?', { id })
    elseif action == 'clearhold' then
        MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { id })
        MySQL.update.await('UPDATE player_vehicles SET depotprice = 0 WHERE id = ?', { id })
    else
        return false
    end
    BG.log('admin_fix', { vehicleId = id, plate = row.plate, actor = src, details = action })
    Vehicles.notify(src, 'fixed', 'success')
    return true
end)
