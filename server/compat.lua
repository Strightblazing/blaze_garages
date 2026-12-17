-- qbx_garages compatibility (fxmanifest: provide 'qbx_garages'), so other resources keep working:
--   qbx_properties: exports.qbx_garages:RegisterGarage(name, { label, vehicleType, accessPoints, canAccess })
--   sd-phone (garage app, System = 'qbx_garages'): exports.qbx_garages:GetGarages()
-- Then the start-up sequence for the whole resource.

local function toQbx(g)
    local points = {}
    for i, s in ipairs(g.spawns or {}) do
        points[i] = { coords = i == 1 and vec4(BG.zoneCenter(g.zone).x, BG.zoneCenter(g.zone).y, BG.zoneCenter(g.zone).z, s.w) or s, spawn = s }
    end
    return {
        label = g.label,
        vehicleType = g.vehicleType,
        type = g.type == 'depot' and 'depot' or nil,
        groups = g.job or g.gang,
        shared = g.shared,
        accessPoints = points,
    }
end

local function registerGarage(name, def) Garages.register(name, def) end
local function getGarages()
    local out = {}
    for id, g in pairs(Garages.list) do if g.enabled then out[id] = toQbx(g) end end
    return out
end
local function getGarage(name) local g = Garages.get(name) return g and toQbx(g) end

exports('RegisterGarage', registerGarage)
exports('GetGarages', getGarages)
exports('GetGarage', getGarage)

-- Same exports under the qbx_garages name, for resources that call exports.qbx_garages:*
for name, fn in pairs({ RegisterGarage = registerGarage, GetGarages = getGarages, GetGarage = getGarage }) do
    AddEventHandler(('__cfx_export_qbx_garages_%s'):format(name), function(setCB) setCB(fn) end)
end

-- Blaze exports
exports('GetVehicleLocation', function(plate)
    local row = MySQL.single.await(('SELECT %s FROM player_vehicles WHERE plate = ? OR fakeplate = ? LIMIT 1'):format(DB.VEH_COLS), { plate, plate })
    if not row then return nil end
    return { garage = row.garage, state = row.state, inWorld = Vehicles.entityOf(row.id) ~= nil }
end)

---------------------------------------------------------------------------------------------------
-- qbx_properties starts before us and registers its garages at its own start, so read them here too.
-- Access is checked live against the properties table (owner and keyholders), so key changes apply at once.
---------------------------------------------------------------------------------------------------
local function propertyAccess(propertyName)
    return function(src)
        local pd = Access.data(src)
        if not pd then return false end
        local row = MySQL.single.await('SELECT owner, keyholders FROM properties WHERE property_name = ? LIMIT 1', { propertyName })
        if not row or not row.owner then return false end
        if row.owner == pd.citizenid then return true end
        local ok, keys = pcall(json.decode, row.keyholders or '[]')
        for _, cid in pairs(ok and type(keys) == 'table' and keys or {}) do
            if cid == pd.citizenid then return true end
        end
        return false
    end
end

local function loadProperties()
    if GetResourceState('qbx_properties') == 'missing' then return 0 end
    local ok, rows = pcall(MySQL.query.await, 'SELECT property_name, garage FROM properties WHERE owner IS NOT NULL AND garage IS NOT NULL')
    if not ok or not rows then return 0 end
    for _, p in ipairs(rows) do
        local okG, gar = pcall(json.decode, p.garage)
        if okG and type(gar) == 'table' and gar.x then
            Garages.register('property_' .. string.gsub(string.lower(p.property_name), ' ', '_'), {
                label = p.property_name, vehicleType = 'car',
                accessPoints = { { coords = vec4(gar.x, gar.y, gar.z, gar.w or 0.0) } },
                canAccess = propertyAccess(p.property_name),
            })
        end
    end
    return #rows
end

---------------------------------------------------------------------------------------------------
-- Start-up
---------------------------------------------------------------------------------------------------
BG.stats = {}
CreateThread(function()
    DB.setup()
    Garages.load()
    BG.stats.properties = loadProperties()
    Vehicles.migrate()
    BG.stats.adopted, BG.stats.toDepot = Vehicles.startup()
    if (BG.stats.toDepot or 0) > 0 then
        print(('^3[%s]^7 %d vehicles left out last session went to the depot.'):format(BG.RES, BG.stats.toDepot))
    end
    if GetResourceState('qbx_vehicles') ~= 'started' then
        print(('^1[%s] qbx_vehicles is not running. Start it before blaze_garages (it comes with Qbox).^7'):format(BG.RES))
    end
    for _, r in ipairs({ 'op-garages', 'qb-garages', 'jg-advancedgarages', 'cd_garage', 'qs-advancedgarages' }) do
        local st = GetResourceState(r)
        if st == 'started' or st == 'starting' then
            print(('^1[%s] %s is running too! Stop it: two garage scripts fight over the same vehicles.^7'):format(BG.RES, r))
        end
    end
end)
