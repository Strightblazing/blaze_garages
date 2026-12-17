-- Admin menu (/garageadmin, and /garagecheck <plate> opens it on one vehicle).
-- Every callback checks the admin ace first. Every change is written to blaze_garages_log.
Admin = {}

local function deny(src)
    if Access.isAdmin(src) then return false end
    Vehicles.notify(src, 'no_access')
    return true
end

local function inList(n) return ('?,'):rep(n):sub(1, -2) end

--- citizenid -> 'First Last' for a batch of rows (one query)
local function ownerNames(rows)
    local cids, seen = {}, {}
    for _, r in ipairs(rows) do
        if r.citizenid and not seen[r.citizenid] then seen[r.citizenid] = true cids[#cids + 1] = r.citizenid end
    end
    local out = {}
    if #cids == 0 then return out end
    local q = ('SELECT citizenid, charinfo FROM players WHERE citizenid IN (%s)'):format(inList(#cids))
    for _, p in ipairs(MySQL.query.await(q, cids) or {}) do
        local ok, c = pcall(json.decode, p.charinfo or '{}')
        c = ok and type(c) == 'table' and c or {}
        out[p.citizenid] = ('%s %s'):format(c.firstname or '?', c.lastname or '?')
    end
    return out
end

local function holdsFor(ids)
    local out = {}
    if #ids == 0 then return out end
    local q = ('SELECT vehicle_id, reason, fee, release_at, officer FROM blaze_garages_impounds WHERE vehicle_id IN (%s)'):format(inList(#ids))
    for _, h in ipairs(MySQL.query.await(q, ids) or {}) do out[h.vehicle_id] = h end
    return out
end

local function status(row, hold)
    if row.state == BG.State.GARAGED then return 'stored' end
    if row.state == BG.State.IMPOUNDED then return hold and 'impounded' or 'depot' end
    return Vehicles.entityOf(row.id) and 'out' or 'lost'
end

--- Rows -> admin list entries (owner name, garage label, status)
local function entries(rows)
    local names = ownerNames(rows)
    local ids = {}
    for i, r in ipairs(rows) do ids[i] = r.id end
    local holds = holdsFor(ids)
    local out = {}
    for i, r in ipairs(rows) do
        local e = Vehicles.entry(r, false)
        local g = Garages.get(r.garage)
        e.owner = names[r.citizenid] or r.citizenid or '-'
        e.garage = r.garage
        e.garageLabel = g and g.label or (r.garage or '-')
        e.status = status(r, holds[r.id])
        e.hold = holds[r.id]
        e.inWorld = Vehicles.entityOf(r.id) ~= nil
        out[i] = e
    end
    return out
end

---------------------------------------------------------------------------------------------------
-- Find
---------------------------------------------------------------------------------------------------
lib.callback.register('blaze_garages:admin:search', function(src, query)
    if deny(src) then return nil end
    query = tostring(query or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #query < 2 then return {} end
    local like = '%' .. query:gsub('[%%_]', '') .. '%'
    -- owner names live in the players' charinfo JSON
    local cids = {}
    local nq = [[SELECT citizenid FROM players WHERE citizenid = ?
        OR CONCAT(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')), ' ', JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname'))) LIKE ? LIMIT 25]]
    for _, p in ipairs(MySQL.query.await(nq, { query, like }) or {}) do cids[#cids + 1] = p.citizenid end
    local params = { like, like, like }
    local where = 'plate LIKE ? OR fakeplate LIKE ? OR vehicle LIKE ?'
    if #cids > 0 then
        where = where .. (' OR citizenid IN (%s)'):format(inList(#cids))
        for _, c in ipairs(cids) do params[#params + 1] = c end
    end
    local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE %s ORDER BY id DESC LIMIT 50'):format(DB.VEH_COLS, where), params) or {}
    return entries(rows)
end)

lib.callback.register('blaze_garages:admin:vehicle', function(src, id)
    if deny(src) then return nil end
    local row = DB.vehicle(tonumber(id) or 0)
    if not row then return nil end
    return entries({ row })[1]
end)

function Admin.byPlate(plate)
    plate = BG.trimPlate(plate):upper()
    return MySQL.scalar.await('SELECT id FROM player_vehicles WHERE plate = ? OR fakeplate = ? LIMIT 1', { plate, plate })
end

lib.callback.register('blaze_garages:admin:players', function(src)
    if deny(src) then return nil end
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        local p = exports.qbx_core:GetPlayer(tonumber(id))
        if p then
            local c = p.PlayerData.charinfo or {}
            out[#out + 1] = { id = tonumber(id), citizenid = p.PlayerData.citizenid, name = ('%s %s'):format(c.firstname or '?', c.lastname or '?') }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end)

lib.callback.register('blaze_garages:admin:playerVehicles', function(src, citizenid)
    if deny(src) then return nil end
    local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE citizenid = ? ORDER BY id'):format(DB.VEH_COLS), { citizenid }) or {}
    return entries(rows)
end)

---------------------------------------------------------------------------------------------------
-- One vehicle
---------------------------------------------------------------------------------------------------
--- Resolve 'server id' or 'citizenid' to a citizenid that exists
local function citizen(v)
    v = tostring(v or ''):gsub('%s', '')
    local sid = tonumber(v)
    if sid then
        local p = exports.qbx_core:GetPlayer(sid)
        if p then return p.PlayerData.citizenid end
    end
    if MySQL.scalar.await('SELECT 1 FROM players WHERE citizenid = ?', { v }) then return v end
    return nil
end

local ACTIONS = {}

ACTIONS.delete = function(src, row, arg)
    if BG.trimPlate(arg or ''):upper() ~= BG.trimPlate(row.plate):upper() then Vehicles.notify(src, 'admin_plate_mismatch') return false end
    local veh = Vehicles.entityOf(row.id)
    if veh then Vehicles.remove(veh) end
    MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { row.id })
    exports.qbx_vehicles:DeletePlayerVehicles('vehicleId', row.id)
    return true, ('deleted %s (%s, owner %s)'):format(row.vehicle, row.plate, row.citizenid or '-')
end

ACTIONS.store = function(src, row, arg)
    local g = Garages.get(arg) or Garages.get(row.garage)
    if not g or g.type == 'depot' then g = Garages.get(Garages.fallbackFor(BG.modelGarageType(row.vehicle))) end
    if not g then return false end
    local veh = Vehicles.entityOf(row.id)
    if veh then
        local s = Vehicles.readState(veh)
        MySQL.update.await('UPDATE player_vehicles SET fuel = ?, engine = ?, body = ? WHERE id = ?', { s.fuel, s.engine, s.body, row.id })
        Vehicles.remove(veh)
    end
    MySQL.update.await('UPDATE player_vehicles SET state = 1, garage = ?, depotprice = 0 WHERE id = ?', { g.id, row.id })
    MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { row.id })
    return true, 'stored at ' .. g.id
end

ACTIONS.depot = function(src, row)
    local veh = Vehicles.entityOf(row.id)
    if veh then Vehicles.remove(veh) end
    MySQL.update.await('UPDATE player_vehicles SET state = 2 WHERE id = ?', { row.id })
    return true, 'sent to depot'
end

ACTIONS.clearhold = function(src, row)
    MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { row.id })
    MySQL.update.await('UPDATE player_vehicles SET depotprice = 0 WHERE id = ?', { row.id })
    return true, 'hold cleared'
end

ACTIONS.owner = function(src, row, arg)
    local cid = citizen(arg)
    if not cid then Vehicles.notify(src, 'admin_no_player') return false end
    local ok = exports.qbx_vehicles:SetPlayerVehicleOwner(row.id, cid)
    if not ok then return false end
    MySQL.update.await('UPDATE player_vehicles SET job_owner = NULL WHERE id = ?', { row.id })
    return true, ('owner %s -> %s'):format(row.citizenid or '-', cid)
end

ACTIONS.plate = function(src, row, arg)
    local plate = tostring(arg or ''):upper():gsub('^%s+', ''):gsub('%s+$', '')
    if not plate:match('^[A-Z0-9 ]+$') or #plate < 1 or #plate > 8 then Vehicles.notify(src, 'admin_bad_plate') return false end
    if MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE (plate = ? OR fakeplate = ?) AND id <> ?', { plate, plate, row.id }) then
        Vehicles.notify(src, 'admin_plate_taken') return false
    end
    MySQL.update.await([[UPDATE player_vehicles SET plate = ?,
        mods = IF(JSON_VALID(mods), JSON_SET(mods, '$.plate', ?), mods) WHERE id = ?]], { plate, plate, row.id })
    local veh = Vehicles.entityOf(row.id)
    if veh and not row.fakeplate then
        SetVehicleNumberPlateText(veh, plate)
        Keys.give(src, plate, veh)
    end
    return true, ('plate %s -> %s'):format(row.plate, plate)
end

ACTIONS.repair = function(src, row)
    MySQL.update.await([[UPDATE player_vehicles SET fuel = 100, engine = 1000, body = 1000,
        mods = IF(JSON_VALID(mods), JSON_REMOVE(JSON_SET(mods, '$.engineHealth', 1000, '$.bodyHealth', 1000, '$.tankHealth', 1000,
            '$.fuelLevel', 100, '$.dirtLevel', 0), '$.tyres', '$.windows', '$.doors'), mods) WHERE id = ?]], { row.id })
    local veh = Vehicles.entityOf(row.id)
    if veh then
        Keys.setFuel(veh, 100, src)
        TriggerClientEvent('blaze_garages:client:adminRepair', NetworkGetEntityOwner(veh), NetworkGetNetworkIdFromEntity(veh))
    end
    return true, 'repaired + fuelled'
end

ACTIONS.keys = function(src, row)
    local veh = Vehicles.entityOf(row.id)
    Keys.give(src, BG.trimPlate(row.fakeplate or row.plate), veh)
    return true, 'keys to admin'
end

ACTIONS.bring = function(src, row)
    local veh = Vehicles.entityOf(row.id)
    if not veh then Vehicles.notify(src, 'admin_not_out') return false end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r = math.rad(h)
    SetEntityCoords(veh, c.x - math.sin(r) * 4.0, c.y + math.cos(r) * 4.0, c.z, false, false, false, false)
    SetEntityHeading(veh, h)
    return true, 'brought to admin'
end

--- Spawn a stored / depot car next to the admin (it's then out like any other)
ACTIONS.spawn = function(src, row)
    if Vehicles.entityOf(row.id) then Vehicles.notify(src, 'still_in_world') return false end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r = math.rad(h)
    local spawn = vec4(c.x - math.sin(r) * 4.0, c.y + math.cos(r) * 4.0, c.z, h)
    local claimed = MySQL.update.await('UPDATE player_vehicles SET state = 0 WHERE id = ? AND state <> 0', { row.id })
    if claimed ~= 1 then return false end
    local g = Garages.get(row.garage) or { id = 'admin', spawns = {} }
    local veh = Vehicles.spawnRow(src, g, row, spawn)
    if not veh then
        MySQL.update.await('UPDATE player_vehicles SET state = ? WHERE id = ?', { row.state, row.id })
        Vehicles.notify(src, 'spawn_failed')
        return false
    end
    MySQL.query.await('DELETE FROM blaze_garages_impounds WHERE vehicle_id = ?', { row.id })
    return true, 'spawned at admin'
end

lib.callback.register('blaze_garages:admin:action', function(src, id, action, arg)
    if deny(src) then return false end
    local fn = ACTIONS[action]
    id = tonumber(id)
    if not fn or not id or not Vehicles.lock(id) then return false end
    local ok, res, details = pcall(function()
        local row = DB.vehicle(id)
        if not row then Vehicles.notify(src, 'admin_gone') return false end
        local done, text = fn(src, row, arg)
        if done then BG.log('admin_' .. action, { vehicleId = id, plate = row.plate, citizenid = row.citizenid, actor = src, details = text }) end
        return done, text
    end)
    Vehicles.unlock(id)
    if not ok then print(('^1[%s]^7 admin %s error: %s'):format(BG.RES, action, res)) return false end
    if res then Vehicles.notify(src, 'admin_done', 'success', details or action) end
    return res
end)

--- Where is it? (to teleport to the car)
lib.callback.register('blaze_garages:admin:coords', function(src, id)
    if deny(src) then return nil end
    local veh = Vehicles.entityOf(tonumber(id) or 0)
    return veh and GetEntityCoords(veh) or nil
end)

---------------------------------------------------------------------------------------------------
-- Give a new vehicle
---------------------------------------------------------------------------------------------------
lib.callback.register('blaze_garages:admin:give', function(src, target, model, garage)
    if deny(src) then return false end
    local cid = citizen(target)
    if not cid then Vehicles.notify(src, 'admin_no_player') return false end
    model = tostring(model or ''):lower():gsub('%s', '')
    if model == '' then return false end
    local g = Garages.get(garage)
    if not g or g.type == 'depot' then g = Garages.get(Garages.fallbackFor(BG.modelGarageType(model))) end
    local id, err = exports.qbx_vehicles:CreatePlayerVehicle({ model = model, citizenid = cid, garage = g and g.id })
    if not id then
        Vehicles.notify(src, 'admin_give_failed', 'error', err and err.message or '?')
        return false
    end
    local plate = MySQL.scalar.await('SELECT plate FROM player_vehicles WHERE id = ?', { id })
    BG.log('admin_give', { vehicleId = id, plate = plate, citizenid = cid, actor = src, details = ('%s -> %s'):format(model, g and g.id or '-') })
    Vehicles.notify(src, 'admin_given', 'success', BG.vehicleLabel(model), plate or '?', g and g.label or '-')
    local p = exports.qbx_core:GetPlayerByCitizenId(cid)
    if p then Vehicles.notify(p.PlayerData.source, 'received', 'success', BG.vehicleLabel(model), plate or '?') end
    return true
end)

---------------------------------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------------------------------
lib.callback.register('blaze_garages:admin:overview', function(src)
    if deny(src) then return nil end
    local counts = { total = 0, stored = 0, out = 0, depot = 0, holds = 0, inWorld = #Vehicles.trackedIds() }
    for _, r in ipairs(MySQL.query.await('SELECT state, COUNT(*) AS n FROM player_vehicles GROUP BY state') or {}) do
        counts.total = counts.total + r.n
        if r.state == BG.State.GARAGED then counts.stored = r.n
        elseif r.state == BG.State.OUT then counts.out = r.n
        elseif r.state == BG.State.IMPOUNDED then counts.depot = r.n end
    end
    counts.holds = MySQL.scalar.await('SELECT COUNT(*) FROM blaze_garages_impounds') or 0
    local per = {}
    for _, r in ipairs(MySQL.query.await('SELECT garage, COUNT(*) AS n FROM player_vehicles WHERE state = 1 GROUP BY garage') or {}) do
        per[r.garage or '-'] = r.n
    end
    local garages = {}
    for id, g in pairs(Garages.list) do
        garages[#garages + 1] = { id = id, label = g.label, type = g.type, count = per[id] or 0, enabled = g.enabled }
        per[id] = nil
    end
    for id, n in pairs(per) do garages[#garages + 1] = { id = id, label = id, type = 'unknown', count = n } end
    table.sort(garages, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.label < b.label end)
    return { counts = counts, garages = garages }
end)

---------------------------------------------------------------------------------------------------
-- Cleanup (each: count first, then run after the admin confirms)
---------------------------------------------------------------------------------------------------
local CLEAN = {}

-- cars marked out that aren't in the world
CLEAN.lost = {
    count = function()
        local ids = Vehicles.trackedIds()
        if #ids == 0 then return MySQL.scalar.await('SELECT COUNT(*) FROM player_vehicles WHERE state = 0') or 0 end
        return MySQL.scalar.await(('SELECT COUNT(*) FROM player_vehicles WHERE state = 0 AND id NOT IN (%s)'):format(inList(#ids)), ids) or 0
    end,
    run = function()
        local ids = Vehicles.trackedIds()
        if #ids == 0 then return MySQL.update.await('UPDATE player_vehicles SET state = 2 WHERE state = 0') end
        return MySQL.update.await(('UPDATE player_vehicles SET state = 2 WHERE state = 0 AND id NOT IN (%s)'):format(inList(#ids)), ids)
    end,
}

-- vehicles whose owner character no longer exists (job vehicles are left alone)
CLEAN.orphans = {
    count = function()
        return MySQL.scalar.await([[SELECT COUNT(*) FROM player_vehicles pv LEFT JOIN players p ON p.citizenid = pv.citizenid
            WHERE p.citizenid IS NULL AND pv.job_owner IS NULL]]) or 0
    end,
    run = function()
        return MySQL.update.await([[DELETE pv FROM player_vehicles pv LEFT JOIN players p ON p.citizenid = pv.citizenid
            WHERE p.citizenid IS NULL AND pv.job_owner IS NULL]])
    end,
}

-- impound records for cars that aren't impounded any more (or were deleted)
CLEAN.holds = {
    count = function()
        return MySQL.scalar.await([[SELECT COUNT(*) FROM blaze_garages_impounds i LEFT JOIN player_vehicles pv ON pv.id = i.vehicle_id
            WHERE pv.id IS NULL OR pv.state <> 2]]) or 0
    end,
    run = function()
        return MySQL.update.await([[DELETE i FROM blaze_garages_impounds i LEFT JOIN player_vehicles pv ON pv.id = i.vehicle_id
            WHERE pv.id IS NULL OR pv.state <> 2]])
    end,
}

-- models the admin's game doesn't have: the client checks the list, the server deletes those rows
local function modelRows(models)
    if type(models) ~= 'table' or #models == 0 then return 0 end
    local clean = {}
    for _, m in ipairs(models) do if type(m) == 'string' and m ~= '' then clean[#clean + 1] = m:lower() end end
    return clean
end

lib.callback.register('blaze_garages:admin:models', function(src)
    if deny(src) then return nil end
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT vehicle, COUNT(*) AS n FROM player_vehicles WHERE vehicle IS NOT NULL GROUP BY vehicle') or {}) do
        out[#out + 1] = { model = r.vehicle, count = r.n }
    end
    return out
end)

lib.callback.register('blaze_garages:admin:cleanCount', function(src, kind)
    if deny(src) then return nil end
    local c = CLEAN[kind]
    return c and c.count() or 0
end)

lib.callback.register('blaze_garages:admin:clean', function(src, kind, models)
    if deny(src) then return false end
    local n
    if kind == 'models' then
        local list = modelRows(models)
        if type(list) ~= 'table' or #list == 0 then return 0 end
        for _, id in ipairs(Vehicles.trackedIds()) do
            local row = DB.vehicle(id)
            for _, m in ipairs(list) do if row and row.vehicle == m then Vehicles.remove(Vehicles.entityOf(id)) end end
        end
        MySQL.query.await(('DELETE i FROM blaze_garages_impounds i JOIN player_vehicles pv ON pv.id = i.vehicle_id WHERE pv.vehicle IN (%s)'):format(inList(#list)), list)
        n = MySQL.update.await(('DELETE FROM player_vehicles WHERE vehicle IN (%s)'):format(inList(#list)), list)
    else
        local c = CLEAN[kind]
        if not c then return false end
        n = c.run()
    end
    BG.log('admin_clean', { actor = src, details = ('%s: %s rows'):format(kind, tostring(n)) })
    Vehicles.notify(src, 'admin_cleaned', 'success', n or 0)
    return n or 0
end)

---------------------------------------------------------------------------------------------------
-- Logs
---------------------------------------------------------------------------------------------------
lib.callback.register('blaze_garages:admin:logs', function(src, plate)
    if deny(src) then return nil end
    if plate and plate ~= '' then
        plate = BG.trimPlate(plate):upper()
        return MySQL.query.await([[SELECT action, plate, citizenid, actor, details, UNIX_TIMESTAMP(created_at) AS at
            FROM blaze_garages_log WHERE plate = ? ORDER BY id DESC LIMIT 50]], { plate }) or {}
    end
    return MySQL.query.await([[SELECT action, plate, citizenid, actor, details, UNIX_TIMESTAMP(created_at) AS at
        FROM blaze_garages_log ORDER BY id DESC LIMIT 50]]) or {}
end)

---------------------------------------------------------------------------------------------------
-- Command
---------------------------------------------------------------------------------------------------
lib.addCommand(Config.Commands.admin, { help = 'Blaze Garages: admin menu (find, fix, delete, give vehicles)' }, function(src)
    if deny(src) then return end
    TriggerClientEvent('blaze_garages:client:admin', src)
end)
