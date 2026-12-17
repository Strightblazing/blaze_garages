-- Owned vehicles: list, take out, park, save. The server does every write; clients only ask.
--
-- How saving stays correct:
--   * Taking a car out flips its row to OUT with "WHERE state = GARAGED" first, so two clicks (or two players on a
--     shared garage) can't spawn it twice. If the spawn fails the row goes back to GARAGED.
--   * Every car we spawn carries its row id in the 'vehicleid' statebag, so saves hit the exact row (fake plates too).
--   * The server keeps a list of the cars that are out and saves fuel / engine / body every Config.AutoSaveMinutes,
--     on resource stop and before a txAdmin restart. Parking saves the full mods.
--   * A car deleted while out (/dv, wreck cleanup, another script) goes to the depot right away.
--   * On start, cars still marked OUT that aren't in the world go to the depot; ones that are (resource restart)
--     are picked up again.
Vehicles = {}

local tracked = {}   -- entity -> { id, last = { fuel, engine, body } }
local byId = {}      -- vehicle id -> entity
local busy = {}      -- vehicle id -> true while a take-out / park / release runs
local removing = {}  -- entity -> true when WE delete it (park, impound), so entityRemoved doesn't depot it

local persistenceOn = GetConvar('qbx:enableVehiclePersistence', 'false') == 'true'
local persistenceFull = persistenceOn and GetConvar('qbx:vehiclePersistenceType', 'semi') == 'full'

function Vehicles.notify(src, key, kind, ...)
    UI.notify(src, { description = T(key, ...), type = kind or 'error' })
end
local notify = Vehicles.notify

function Vehicles.lock(id) if busy[id] then return false end busy[id] = true return true end
function Vehicles.unlock(id) busy[id] = nil end

--- The world entity of a vehicle row, if it's out and still exists
function Vehicles.entityOf(id)
    local e = byId[id]
    if e and DoesEntityExist(e) then return e end
    if e then byId[id], tracked[e] = nil, nil end
    return nil
end

--- Row ids of every car we know is out in the world right now
function Vehicles.trackedIds()
    local ids = {}
    for veh, t in pairs(tracked) do if DoesEntityExist(veh) then ids[#ids + 1] = t.id end end
    return ids
end

function Vehicles.track(veh, id)
    tracked[veh] = { id = id, last = {} }
    byId[id] = veh
end

function Vehicles.untrack(veh)
    local t = tracked[veh]
    if t then byId[t.id] = nil end
    tracked[veh] = nil
end

--- Delete a vehicle WE are removing (park / impound / recall): no depot, no qbx persistence respawn
function Vehicles.remove(veh)
    if not DoesEntityExist(veh) then return end
    removing[veh] = true
    Entity(veh).state:set('persisted', nil, true)
    Vehicles.untrack(veh)
    DeleteEntity(veh)
    SetTimeout(5000, function() removing[veh] = nil end)
end

--- Health and fuel straight from the entity
function Vehicles.readState(veh)
    return {
        fuel = math.floor((Keys.getFuel(veh) or 100) + 0.5),
        engine = BG.round(GetVehicleEngineHealth(veh), 1),
        body = BG.round(GetVehicleBodyHealth(veh), 1),
    }
end

-- Columns + the same values inside the mods JSON (qbx_vehicles reads props.fuelLevel / engineHealth / bodyHealth)
local SAVE_STATE = [[UPDATE player_vehicles SET fuel = ?, engine = ?, body = ?,
    mods = IF(JSON_VALID(mods), JSON_SET(mods, '$.fuelLevel', ?, '$.engineHealth', ?, '$.bodyHealth', ?), mods)
    WHERE id = ?]]

--- Save fuel / engine / body of every tracked car that changed (one batched query)
function Vehicles.saveAll(force)
    local batch = {}
    for veh, t in pairs(tracked) do
        if DoesEntityExist(veh) then
            local s = Vehicles.readState(veh)
            local l = t.last
            if force or s.fuel ~= l.fuel or s.engine ~= l.engine or s.body ~= l.body then
                batch[#batch + 1] = { s.fuel, s.engine, s.body, s.fuel, s.engine, s.body, t.id }
                t.last = s
            end
        end
    end
    if #batch > 0 then
        MySQL.prepare.await(SAVE_STATE, batch)
        BG.debug(('autosave: %d vehicles'):format(#batch))
    end
    return #batch
end

---------------------------------------------------------------------------------------------------
-- Rows -> menu entries
---------------------------------------------------------------------------------------------------
local function pct(health) return math.max(0, math.min(100, math.floor((tonumber(health) or 1000) / 10 + 0.5))) end

function Vehicles.entry(row, here)
    local g = Garages.get(row.garage)
    return {
        id = row.id, model = row.vehicle, label = BG.vehicleLabel(row.vehicle), nickname = row.nickname,
        plate = BG.trimPlate(row.fakeplate or row.plate), realPlate = BG.trimPlate(row.plate),
        fuel = math.floor(tonumber(row.fuel) or 100), engine = pct(row.engine), body = pct(row.body),
        dirt = math.max(0, math.min(100, math.floor((tonumber(row.dirt) or 0) / 15 * 100 + 0.5))),
        tyres = tonumber(row.tyres) or 0,
        state = row.state, garage = row.garage, garageLabel = g and g.label or row.garage,
        here = here, jobOwner = row.job_owner, citizenid = row.citizenid,
        known = BG.vehicleInfo(row.vehicle) ~= nil,
        out = row.state == BG.State.OUT and Vehicles.entityOf(row.id) ~= nil,
    }
end

--- The garage a stored row really lives in: its own garage when that exists and takes its vehicle type, else the
--- fallback garage for its type (a deleted garage, an old script's name, a boat saved to a car garage...)
function Vehicles.homeOf(row)
    local vtype = BG.modelGarageType(row.vehicle)
    local g = Garages.get(row.garage)
    if g and (g.vehicleType == vtype or g.runtime) then return row.garage end
    if row.garage and row.garage:find('^property_') then return row.garage end -- property not registered yet
    return Garages.fallbackFor(vtype) or row.garage
end

--- What a garage shows this player: { here = {...}, elsewhere = {...}, fleet = {...} }
function Vehicles.listFor(src, g)
    local pd = Access.data(src)
    local cid = pd.citizenid
    local here, elsewhere, seen = {}, {}, {}

    local function add(row, isHere)
        if seen[row.id] then return end
        if BG.modelGarageType(row.vehicle) ~= g.vehicleType then return end
        seen[row.id] = true
        local e = Vehicles.entry(row, isHere)
        if isHere then here[#here + 1] = e else elsewhere[#elsewhere + 1] = e end
    end

    if g.type == 'job' then
        local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE job_owner = ? AND garage = ? AND state = 1'):format(DB.VEH_COLS), { g.job, g.id }) or {}
        for _, r in ipairs(rows) do add(r, true) end
    else
        if g.shared then
            local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE garage = ? AND state = 1 AND job_owner IS NULL'):format(DB.VEH_COLS), { g.id }) or {}
            for _, r in ipairs(rows) do add(r, true) end
        end
        local mine = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE citizenid = ? AND job_owner IS NULL'):format(DB.VEH_COLS), { cid }) or {}
        for _, r in ipairs(mine) do
            if r.state == BG.State.GARAGED then r.garage = Vehicles.homeOf(r) end
            add(r, r.garage == g.id and r.state == BG.State.GARAGED)
        end
    end

    local sort = function(a, b) return (a.nickname or a.label) < (b.nickname or b.label) end
    table.sort(here, sort)
    table.sort(elsewhere, sort)
    return { here = here, elsewhere = elsewhere, fleet = Fleet and Fleet.listFor(src, g) or {}, transferFee = Config.Prices.transfer or 0 }
end

lib.callback.register('blaze_garages:list', function(src, garageId)
    local g, why = Access.useGarage(src, garageId)
    if not g then notify(src, why) return nil end
    if g.type == 'depot' then return Depot.listFor(src, g) end
    return Vehicles.listFor(src, g)
end)

--- Saved props of one of the player's vehicles (spawn preview)
lib.callback.register('blaze_garages:props', function(src, garageId, id)
    local g = Access.useGarage(src, garageId)
    local row = g and DB.vehicle(id)
    if not row or not Vehicles.mayTake(src, g, row) then return nil end
    local props = DB.props(id)
    props.plate = BG.trimPlate(row.fakeplate or row.plate)
    return props, row.vehicle
end)

---------------------------------------------------------------------------------------------------
-- Spawning
---------------------------------------------------------------------------------------------------
--- First spawn point with no vehicle on it
function Vehicles.freeSpawn(g)
    local all = GetAllVehicles()
    local r = Config.Spawn.clearRadius
    for _, s in ipairs(g.spawns or {}) do
        local free = true
        for i = 1, #all do
            if #(GetEntityCoords(all[i]) - vec3(s.x, s.y, s.z)) < r then free = false break end
        end
        if free then return s end
    end
    return nil
end

--- Spawn a vehicle for a player at a garage. props must carry the plate to show. Returns the entity or nil.
--- opts: { driveOff = true } warps the player in with the engine on (driving out of an interior)
function Vehicles.spawn(src, g, model, props, spawn, opts)
    local ped = GetPlayerPed(src)
    local ok, netId, veh = pcall(qbx.spawnVehicle, {
        model = model,
        spawnSource = spawn,
        props = props,
        warp = ((opts and opts.driveOff) or Config.Spawn.warpIn) and ped or nil,
    })
    if not ok or not veh or not DoesEntityExist(veh) then
        print(('^1[%s]^7 Could not spawn %s at %s: %s'):format(BG.RES, tostring(model), g.id, tostring(netId)))
        return nil
    end
    if Config.Spawn.locked and not (opts and opts.driveOff) then SetVehicleDoorsLocked(veh, 2) end
    TriggerClientEvent('blaze_garages:client:spawned', src, netId, { engineOn = (opts and opts.driveOff) or Config.Spawn.engineOn })
    return veh, netId
end

--- May this player take this row out of this garage?
function Vehicles.mayTake(src, g, row)
    local pd = Access.data(src)
    if not pd or not row then return false end
    if g.type == 'job' then return row.job_owner == g.job end
    if row.job_owner then return false end
    if row.citizenid == pd.citizenid then return true end
    return g.shared and row.garage == g.id
end

--- Spawn an owned row (after its state was set to OUT). Returns the entity or nil.
function Vehicles.spawnRow(src, g, row, spawn, opts)
    local props = DB.props(row.id)
    props.plate = BG.trimPlate(row.fakeplate or row.plate)
    props.fuelLevel = tonumber(row.fuel) or props.fuelLevel
    props.engineHealth = tonumber(row.engine) or props.engineHealth
    props.bodyHealth = tonumber(row.body) or props.bodyHealth
    local veh = Vehicles.spawn(src, g, row.vehicle, props, spawn, opts)
    if not veh then return nil end
    Entity(veh).state:set('vehicleid', row.id, true)
    Keys.setFuel(veh, row.fuel, src)
    Keys.give(src, props.plate, veh)
    Vehicles.track(veh, row.id)
    tracked[veh].last = { fuel = math.floor(tonumber(row.fuel) or 100), engine = tonumber(row.engine), body = tonumber(row.body) }
    return veh
end

--- Take a stored vehicle out of garage g (menu, or driving it out of an interior). The caller checked access.
--- beforeSpawn(): optional, runs once every check passed, right before the spawn (interior: leave the instance).
function Vehicles.takeOutRow(src, g, id, beforeSpawn, opts)
    id = tonumber(id)
    if not id or not Vehicles.lock(id) then return false end

    local ok, res = pcall(function()
        local row = DB.vehicle(id)
        if not row or not Vehicles.mayTake(src, g, row) then notify(src, 'not_yours') return false end
        if row.state ~= BG.State.GARAGED or (row.garage ~= g.id and Vehicles.homeOf(row) ~= g.id) then notify(src, 'not_here') return false end
        if BG.modelGarageType(row.vehicle) ~= g.vehicleType then notify(src, 'wrong_type') return false end
        local spawn = Vehicles.freeSpawn(g)
        if not spawn then notify(src, 'spawn_blocked') return false end
        if beforeSpawn then beforeSpawn(spawn) end

        local claimed = MySQL.update.await('UPDATE player_vehicles SET state = 0 WHERE id = ? AND state = 1', { id })
        if claimed ~= 1 then notify(src, 'not_here') return false end

        local veh = Vehicles.spawnRow(src, g, row, spawn, opts)
        if not veh then
            MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE id = ?', { id })
            notify(src, 'spawn_failed')
            return false
        end
        BG.log('takeout', { vehicleId = id, plate = row.plate, citizenid = row.citizenid, actor = src, details = g.id })
        return true
    end)
    Vehicles.unlock(id)
    if not ok then print(('^1[%s]^7 takeOut error: %s'):format(BG.RES, res)) return false end
    return res
end

lib.callback.register('blaze_garages:takeOut', function(src, garageId, id)
    local g, why = Access.useGarage(src, garageId)
    if not g then notify(src, why) return false end
    if g.type == 'depot' then return Depot.release(src, g, id) end
    return Vehicles.takeOutRow(src, g, id)
end)

---------------------------------------------------------------------------------------------------
-- Parking
---------------------------------------------------------------------------------------------------
--- Row id of a world vehicle: statebag first, then its plate (real or fake)
function Vehicles.idOf(veh)
    local id = tonumber(Entity(veh).state.vehicleid)
    if id then return id end
    local plate = BG.trimPlate(GetVehicleNumberPlateText(veh))
    return MySQL.scalar.await('SELECT id FROM player_vehicles WHERE plate = ? OR fakeplate = ? LIMIT 1', { plate, plate })
end

--- Anyone but `src` sitting in the vehicle?
local function otherOccupants(veh, src)
    local mine = GetPlayerPed(src)
    for seat = -1, 6 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped ~= 0 and ped ~= mine then return true end
    end
    return false
end

lib.callback.register('blaze_garages:park', function(src, garageId, netId, props)
    local g, why = Access.useGarage(src, garageId)
    if not g then notify(src, why) return false end
    if g.type == 'depot' then notify(src, 'cant_park_depot') return false end
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return false end
    if #(GetEntityCoords(veh) - GetEntityCoords(GetPlayerPed(src))) > 10.0 then notify(src, 'too_far') return false end
    if not Access.inside(g, GetEntityCoords(veh)) then notify(src, 'too_far') return false end
    if otherOccupants(veh, src) then notify(src, 'occupied') return false end
    if BG.garageTypeOf(GetVehicleType(veh)) ~= g.vehicleType then notify(src, 'wrong_type') return false end

    if Fleet.isFleet(veh) then return Fleet.park(src, g, veh) end

    local id = Vehicles.idOf(veh)
    if not id then notify(src, 'not_owned') return false end
    if not Vehicles.lock(id) then return false end

    local ok, res = pcall(function()
        local row = DB.vehicle(id)
        local pd = Access.data(src)
        if not row then notify(src, 'not_owned') return false end
        if g.type == 'job' then
            if row.job_owner ~= g.job then notify(src, 'job_only') return false end
        elseif row.job_owner then
            notify(src, 'job_vehicle_here') return false
        elseif row.citizenid ~= pd.citizenid then
            notify(src, 'not_yours') return false
        end

        -- Full props from the client, checked against the entity; health and fuel from the server
        local saved = DB.props(id)
        if type(props) ~= 'table' or tonumber(props.model) ~= GetEntityModel(veh) then props = saved end
        local s = Vehicles.readState(veh)
        props.plate = BG.trimPlate(row.plate) -- the real plate always; a fake plate comes off when parked
        props.fuelLevel, props.engineHealth, props.bodyHealth = s.fuel, s.engine, s.body

        MySQL.update.await([[UPDATE player_vehicles SET mods = ?, fuel = ?, engine = ?, body = ?, state = 1, garage = ?,
            fakeplate = NULL, depotprice = 0 WHERE id = ?]], { json.encode(props), s.fuel, s.engine, s.body, g.id, id })
        TriggerEvent('qbx_vehicles:server:vehicleSaved', id)
        Vehicles.remove(veh)
        BG.log('park', { vehicleId = id, plate = row.plate, citizenid = row.citizenid, actor = src, details = g.id })
        return true
    end)
    Vehicles.unlock(id)
    if not ok then print(('^1[%s]^7 park error: %s'):format(BG.RES, res)) return false end
    if res then notify(src, 'parked', 'success') end
    return res
end)

---------------------------------------------------------------------------------------------------
-- Removed while out -> depot
---------------------------------------------------------------------------------------------------
AddEventHandler('entityRemoved', function(entity)
    local t = tracked[entity]
    if not t or removing[entity] then return end
    Vehicles.untrack(entity)
    if persistenceOn and Entity(entity).state.persisted then return end -- qbx_core respawns it
    local ok, s = pcall(Vehicles.readState, entity)
    if not ok then
        MySQL.update('UPDATE player_vehicles SET state = 2 WHERE id = ? AND state = 0', { t.id })
        return
    end
    MySQL.update(SAVE_STATE, { s.fuel, s.engine, s.body, s.fuel, s.engine, s.body, t.id }, function()
        MySQL.update('UPDATE player_vehicles SET state = 2 WHERE id = ? AND state = 0', { t.id })
    end)
    BG.log('depot', { vehicleId = t.id, details = 'removed from the world while out' })
end)

---------------------------------------------------------------------------------------------------
-- Start / stop
---------------------------------------------------------------------------------------------------
--- Pick up cars that are already in the world (resource restart), send the rest of OUT to the depot
function Vehicles.startup()
    local adopted = {}
    for _, veh in ipairs(GetAllVehicles()) do
        local id = tonumber(Entity(veh).state.vehicleid)
        if id and not Entity(veh).state.blazeFleet then
            Vehicles.track(veh, id)
            adopted[#adopted + 1] = id
        end
    end
    if persistenceFull then
        print(('^3[%s]^7 qbx full vehicle persistence is on, so cars left out are respawned by qbx_core instead of going to the depot.'):format(BG.RES))
        return #adopted, 0
    end
    local sent
    if #adopted > 0 then
        sent = MySQL.update.await(('UPDATE player_vehicles SET state = 2 WHERE state = 0 AND id NOT IN (%s)'):format(
            ('?,'):rep(#adopted):sub(1, -2)), adopted)
    else
        sent = MySQL.update.await('UPDATE player_vehicles SET state = 2 WHERE state = 0')
    end
    return #adopted, sent or 0
end

--- One time: cars whose garage isn't a Blaze garage (left by an old garage script) move to the default garage
function Vehicles.migrate()
    if DB.getMeta('migrated_v1') then return end
    if not next(Garages.list) then return end -- no garages yet (starter garages off): try again next start
    local rows = MySQL.query.await('SELECT id, vehicle, garage FROM player_vehicles') or {}
    local batch, moved = {}, {}
    for _, r in ipairs(rows) do
        local home = Vehicles.homeOf(r)
        if home and home ~= r.garage then
            batch[#batch + 1] = { home, r.id }
            moved[home] = (moved[home] or 0) + 1
        end
    end
    if #batch > 0 then MySQL.prepare.await('UPDATE player_vehicles SET garage = ? WHERE id = ?', batch) end
    DB.setMeta('migrated_v1', os.time())
    for home, n in pairs(moved) do
        print(('^2[%s]^7 One-time move: %d vehicles from an old garage script now belong to "%s".'):format(BG.RES, n, home))
    end
end

CreateThread(function()
    while true do
        Wait(math.max(1, Config.AutoSaveMinutes) * 60000)
        Vehicles.saveAll(false)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= BG.RES then return end
    Vehicles.saveAll(true)
end)

AddEventHandler('txAdmin:events:scheduledRestart', function(e)
    if e and e.secondsRemaining and e.secondsRemaining <= 60 then Vehicles.saveAll(true) end
end)
AddEventHandler('txAdmin:events:serverShuttingDown', function() Vehicles.saveAll(true) end)

function Vehicles.trackedCount() local n = 0 for _ in pairs(tracked) do n = n + 1 end return n end
