-- The garages: loaded from the database once, kept in memory, and sent to clients. Creator changes update the memory
-- copy, the database and every client (only the garage that changed is sent).
Garages = { list = {}, ready = false }

local runtime = {} -- garages other resources registered at runtime (qbx_properties): id -> { canAccess = fn }

function Garages.get(id) return id and Garages.list[id] end

--- Every garage, for clients (no server-only fields)
function Garages.forClients()
    local out = {}
    for id, g in pairs(Garages.list) do out[id] = BG.serialize(g) end
    return out
end

local function push(id)
    local g = Garages.list[id]
    TriggerClientEvent('blaze_garages:client:garage', -1, id, g and BG.serialize(g) or nil)
end

--- Save (insert or update) a garage made in the creator, then sync it
function Garages.save(g)
    g = BG.deserialize(g)
    Garages.list[g.id] = g
    MySQL.query.await('INSERT INTO blaze_garages (id, data) VALUES (?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data)',
        { g.id, json.encode(BG.serialize(g)) })
    push(g.id)
    return g
end

--- Delete a garage. Cars stored in it move to the default garage (or another garage of the same vehicle type).
function Garages.delete(id)
    local g = Garages.list[id]
    if not g then return false end
    Garages.list[id] = nil
    MySQL.query.await('DELETE FROM blaze_garages WHERE id = ?', { id })
    local fallback = Garages.fallbackFor(g.vehicleType, id)
    if fallback then
        MySQL.update.await('UPDATE player_vehicles SET garage = ? WHERE garage = ?', { fallback, id })
    end
    push(id)
    return true
end

--- A public garage for this vehicle type, to move orphaned cars into (Config.DefaultGarage first for cars)
function Garages.fallbackFor(vehicleType, except)
    local def = Garages.list[Config.DefaultGarage]
    if vehicleType == 'car' and def and def.id ~= except and def.type == 'public' then return def.id end
    local best
    for id, g in pairs(Garages.list) do
        if id ~= except and g.type == 'public' and g.vehicleType == vehicleType and g.enabled then
            if not best or id < best then best = id end
        end
    end
    return best
end

--- The depot garage that holds a vehicle type (first enabled depot of that type)
function Garages.depotFor(vehicleType)
    local best
    for id, g in pairs(Garages.list) do
        if g.type == 'depot' and g.vehicleType == vehicleType and g.enabled then
            if not best or id < best then best = id end
        end
    end
    return best
end

---------------------------------------------------------------------------------------------------
-- Runtime garages (exports.qbx_garages:RegisterGarage from qbx_properties and similar)
---------------------------------------------------------------------------------------------------
--- qbx_garages-style registration. garage: { label, vehicleType = 'car', accessPoints = {{ coords = vec4, spawn? }}, canAccess = fn(source), groups?, shared? }
function Garages.register(id, def)
    if type(id) ~= 'string' or type(def) ~= 'table' then return end
    local points = def.accessPoints or {}
    local first = points[1] and points[1].coords
    if not first then return end
    local spawns = {}
    for i, p in ipairs(points) do spawns[i] = p.spawn or p.coords end
    local vtype = (def.vehicleType == 'air' or def.vehicleType == 'sea') and def.vehicleType or 'car'
    local size = Config.Creator.boxSize[vtype] or 12.0
    local g = BG.deserialize({
        id = id, label = def.label or id, type = 'property', vehicleType = vtype,
        shared = def.shared == true, enabled = true,
        zone = { kind = 'box', coords = BG.plain(first), size = { x = size, y = size, z = Config.Creator.zoneHeight }, rotation = first.w or 0.0 },
        spawns = (function() local t = {} for i, s in ipairs(spawns) do t[i] = BG.plain(s) end return t end)(),
        blip = { enabled = false },
    })
    if type(def.groups) == 'string' then g.job = def.groups end
    g.runtime = true
    Garages.list[id] = g
    runtime[id] = { canAccess = def.canAccess }
    push(id)
end

function Garages.runtimeAccess(id) return runtime[id] and runtime[id].canAccess end

---------------------------------------------------------------------------------------------------
-- Load
---------------------------------------------------------------------------------------------------
function Garages.load()
    local rows = MySQL.query.await('SELECT id, data FROM blaze_garages') or {}
    if #rows == 0 and Config.StarterGarages and not DB.getMeta('starter_seeded') then
        local starter = BG.starterGarages()
        for _, g in ipairs(starter) do
            MySQL.query.await('INSERT IGNORE INTO blaze_garages (id, data) VALUES (?, ?)', { g.id, json.encode(BG.serialize(g)) })
        end
        DB.setMeta('starter_seeded', os.time())
        print(('^2[%s]^7 Added %d starter garages (Config.StarterGarages). Edit them with /%s.'):format(BG.RES, #starter, Config.Commands.creator))
        rows = MySQL.query.await('SELECT id, data FROM blaze_garages') or {}
    end
    for _, row in ipairs(rows) do
        local ok, data = pcall(json.decode, row.data)
        if ok and type(data) == 'table' then
            data.id = row.id
            local ok2, g = pcall(BG.deserialize, data)
            if ok2 then Garages.list[row.id] = g else print(('^1[%s]^7 Garage %s could not be read: %s'):format(BG.RES, row.id, g)) end
        end
    end
    Garages.ready = true
end

function Garages.count()
    local n = 0
    for _, g in pairs(Garages.list) do if not g.runtime then n = n + 1 end end
    return n
end

lib.callback.register('blaze_garages:getGarages', function()
    while not Garages.ready do Wait(100) end
    return Garages.forClients()
end)
