-- Depot and police impound.
-- A car reaches the depot when it was left out at a restart, deleted / destroyed while out, or impounded by police.
-- The owner pays the fee at a depot of the right vehicle type. A police hold blocks release until its time is up.
Depot = {}

--- Fee for a row: the impound fee when police set one, else the depot fee + damage, capped
function Depot.fee(row, hold)
    if hold then return math.max(0, tonumber(hold.fee) or 0) end
    local base = tonumber(row.depotprice) or 0
    if base <= 0 then base = Config.Prices.depot or 0 end
    local pct = Config.DamageFeePercent or 0
    if pct > 0 then
        local damage = ((1000 - math.min(1000, tonumber(row.engine) or 1000)) + (1000 - math.min(1000, tonumber(row.body) or 1000))) / 2000
        base = base + base * pct / 100 * math.floor(math.max(0, damage) * 10)
    end
    return math.floor(math.min(base, Config.MaxDepotFee or base))
end

local function holdsFor(ids)
    if #ids == 0 then return {} end
    local rows = MySQL.query.await(('SELECT * FROM blaze_garages_impounds WHERE vehicle_id IN (%s)'):format(('?,'):rep(#ids):sub(1, -2)), ids) or {}
    local out = {}
    for _, h in ipairs(rows) do out[h.vehicle_id] = h end
    return out
end

function Depot.listFor(src, g)
    local pd = Access.data(src)
    local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE citizenid = ? AND state IN (0, 2) AND job_owner IS NULL'):format(DB.VEH_COLS), { pd.citizenid }) or {}
    local ids, mine = {}, {}
    for _, r in ipairs(rows) do
        if BG.modelGarageType(r.vehicle) == g.vehicleType then ids[#ids + 1] = r.id mine[#mine + 1] = r end
    end
    local holds = holdsFor(ids)
    local now = os.time()
    local list = {}
    for _, r in ipairs(mine) do
        local e = Vehicles.entry(r, true)
        local h = holds[r.id]
        e.fee = Depot.fee(r, h)
        if h then
            e.impound = { reason = h.reason, officer = h.officer, releaseIn = h.release_at and math.max(0, h.release_at - now) or 0 }
        end
        local veh = Vehicles.entityOf(r.id)
        if veh then
            e.inWorld = true
            local occupied = false
            for seat = -1, 6 do if GetPedInVehicleSeat(veh, seat) ~= 0 then occupied = true break end end
            e.occupied = occupied
        end
        list[#list + 1] = e
    end
    table.sort(list, function(a, b) return (a.nickname or a.label) < (b.nickname or b.label) end)
    return { here = list, elsewhere = {}, fleet = {}, depot = true }
end

--- Pay and take a car out of the depot
function Depot.release(src, g, id)
    id = tonumber(id)
    if not id or not Vehicles.lock(id) then return false end
    local ok, res = pcall(function()
        local pd = Access.data(src)
        local row = DB.vehicle(id)
        if not row or row.citizenid ~= pd.citizenid or row.job_owner then Vehicles.notify(src, 'not_yours') return false end
        if row.state == BG.State.GARAGED then Vehicles.notify(src, 'not_here') return false end
        if BG.modelGarageType(row.vehicle) ~= g.vehicleType then Vehicles.notify(src, 'wrong_type') return false end

        local hold = holdsFor({ id })[id]
        if hold and hold.release_at and hold.release_at > os.time() then
            Vehicles.notify(src, 'on_hold', 'error', math.ceil((hold.release_at - os.time()) / 3600)) return false
        end

        local veh = Vehicles.entityOf(id)
        if veh then
            for seat = -1, 6 do if GetPedInVehicleSeat(veh, seat) ~= 0 then Vehicles.notify(src, 'occupied') return false end end
        end

        local spawn = Vehicles.freeSpawn(g)
        if not spawn then Vehicles.notify(src, 'spawn_blocked') return false end

        local fee = Depot.fee(row, hold)
        if fee > 0 then
            if not Money.charge(src, fee, 'depot-release') then Vehicles.notify(src, 'no_money', 'error', BG.money(fee)) return false end
            local society = hold and hold.society or Config.Society.depot
            Money.deposit(society, fee, hold and 'Impound release' or 'Depot release',
                ('%s · %s'):format(BG.trimPlate(row.plate), BG.name(src)), BG.name(src))
        end

        -- recall: the car is still somewhere in the city, empty
        if veh then
            local s = Vehicles.readState(veh)
            row.fuel, row.engine, row.body = s.fuel, s.engine, s.body
            Vehicles.remove(veh)
        end

        MySQL.update.await('UPDATE player_vehicles SET state = 0, depotprice = 0 WHERE id = ?', { id })
        local spawned = Vehicles.spawnRow(src, g, row, spawn)
        if not spawned then
            MySQL.update.await('UPDATE player_vehicles SET state = 2 WHERE id = ?', { id })
            if fee > 0 then -- refund
                local p = exports.qbx_core:GetPlayer(src)
                if p then p.Functions.AddMoney('bank', fee, 'depot-refund') end
            end
            Vehicles.notify(src, 'spawn_failed')
            return false
        end
        if hold then MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { id }) end
        BG.log('release', { vehicleId = id, plate = row.plate, citizenid = row.citizenid, actor = src, details = ('%s, paid %s'):format(g.id, BG.money(fee)) })
        Vehicles.notify(src, 'released', 'success', BG.money(fee))
        return true
    end)
    Vehicles.unlock(id)
    if not ok then print(('^1[%s]^7 depot release error: %s'):format(BG.RES, res)) return false end
    return res
end

---------------------------------------------------------------------------------------------------
-- Police impound
---------------------------------------------------------------------------------------------------
--- May this player impound right now?
function Depot.canImpound(src)
    local pd = Access.data(src)
    if not pd then return false end
    local min = Config.Impound.jobs[pd.job.name]
    if min == nil then return false end
    return Access.jobOk(pd, pd.job.name, min, Config.Impound.requireDuty)
end

lib.callback.register('blaze_garages:canImpound', function(src) return Depot.canImpound(src) end)

--- Impound a vehicle. data: { reason = string, fee = number, holdHours = number }.
--- Usable by other resources: exports.blaze_garages:ImpoundVehicle(source, netId, data)
function Depot.impound(src, netId, data)
    data = type(data) == 'table' and data or {}
    if not Depot.canImpound(src) then Vehicles.notify(src, 'no_access') return false end
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return false end
    if #(GetEntityCoords(veh) - GetEntityCoords(GetPlayerPed(src))) > 8.0 then Vehicles.notify(src, 'too_far') return false end
    for seat = -1, 6 do if GetPedInVehicleSeat(veh, seat) ~= 0 then Vehicles.notify(src, 'occupied') return false end end

    local pd = Access.data(src)
    local reason = tostring(data.reason or ''):sub(1, 200)
    if reason == '' then reason = Config.Impound.reasons[1] or 'Impounded' end
    local fee = math.floor(tonumber(data.fee) or Config.Prices.impound or 0)
    fee = math.max(Config.Impound.minFee or 0, math.min(Config.Impound.maxFee or fee, fee))
    local hours = math.max(0, math.min(Config.Impound.maxHoldHours or 0, tonumber(data.holdHours) or 0))

    if Fleet.isFleet(veh) then
        Vehicles.remove(veh)
        Vehicles.notify(src, 'impounded_unowned', 'success')
        return true
    end

    local id = Vehicles.idOf(veh)
    if not id then -- a local's car: just tow it away
        local plate = BG.trimPlate(GetVehicleNumberPlateText(veh))
        Vehicles.remove(veh)
        BG.log('impound', { plate = plate, actor = src, details = 'unowned: ' .. reason })
        Vehicles.notify(src, 'impounded_unowned', 'success')
        return true
    end
    if not Vehicles.lock(id) then return false end
    local ok, res = pcall(function()
        local row = DB.vehicle(id)
        local s = Vehicles.readState(veh)
        local society = Config.Society.impound == 'officer' and pd.job.name or Config.Society.impound
        MySQL.update.await('UPDATE player_vehicles SET state = 2, depotprice = ?, fuel = ?, engine = ?, body = ?, fakeplate = NULL WHERE id = ?',
            { fee, s.fuel, s.engine, s.body, id })
        MySQL.query.await([[INSERT INTO blaze_garages_impounds (vehicle_id, reason, fee, release_at, officer, officer_cid, society)
            VALUES (?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE reason = VALUES(reason), fee = VALUES(fee), release_at = VALUES(release_at),
            officer = VALUES(officer), officer_cid = VALUES(officer_cid), society = VALUES(society), created_at = CURRENT_TIMESTAMP]],
            { id, reason, fee, hours > 0 and (os.time() + math.floor(hours * 3600)) or nil, BG.name(src), pd.citizenid, society })
        Vehicles.remove(veh)
        BG.log('impound', { vehicleId = id, plate = row and row.plate, citizenid = row and row.citizenid, actor = src,
            details = ('%s · fee %s · hold %sh'):format(reason, BG.money(fee), hours) })
        local owner = row and exports.qbx_core:GetPlayerByCitizenId(row.citizenid)
        if owner then
            UI.notify(owner.PlayerData.source, { description = T('your_car_impounded', BG.trimPlate(row.plate), reason), type = 'warning', duration = 10000 })
        end
        return true
    end)
    Vehicles.unlock(id)
    if not ok then print(('^1[%s]^7 impound error: %s'):format(BG.RES, res)) return false end
    if res then Vehicles.notify(src, 'impounded', 'success', BG.money(fee)) end
    return res
end

lib.callback.register('blaze_garages:impound', function(src, netId, data) return Depot.impound(src, netId, data) end)
exports('ImpoundVehicle', Depot.impound)
exports('CanImpound', Depot.canImpound)
