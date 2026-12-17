-- Shared helpers (client and server): locale, vehicle types, zone maths, garage (de)serialising.
lib.locale()

BG = BG or {}
BG.RES = GetCurrentResourceName()
BG.SERVER = IsDuplicityVersion()

-- qbx_vehicles' player_vehicles.state values
BG.State = { OUT = 0, GARAGED = 1, IMPOUNDED = 2 }

--- Translated text: T('key', ...) -> locales/<lang>.json, or the key itself when it's missing
function T(key, ...)
    local s = locale(key, ...)
    return s or key
end

function BG.debug(...)
    if Config.Debug then print(('^5[%s]^7'):format(BG.RES), ...) end
end

---------------------------------------------------------------------------------------------------
-- Vehicle types: GTA type ('automobile', 'boat', 'heli'...) -> garage type ('car', 'air', 'sea')
---------------------------------------------------------------------------------------------------
local TYPE = {
    automobile = 'car', bike = 'car', quadbike = 'car', amphibious_automobile = 'car', amphibious_quadbike = 'car',
    trailer = 'car', train = 'car',
    boat = 'sea', submarine = 'sea',
    heli = 'air', plane = 'air', blimp = 'air',
}
function BG.garageTypeOf(gtaType) return TYPE[gtaType or ''] or 'car' end

-- Qbox's vehicle list, read once (GetVehiclesByName(key) returns EVERY vehicle for an unknown key, so index it here)
local byName, byHash
local function vehicleList()
    if not byName then
        byName, byHash = {}, {}
        local ok, all = pcall(function() return exports.qbx_core:GetVehiclesByName() end)
        for model, v in pairs(ok and all or {}) do
            byName[model] = v
            byHash[v.hash or joaat(model)] = v
        end
    end
    return byName, byHash
end

--- Qbox's shared entry for a model name or hash (nil for unknown / add-on vehicles that aren't listed)
function BG.vehicleInfo(model)
    local names, hashes = vehicleList()
    if type(model) == 'number' then return hashes[model] end
    return names[tostring(model or ''):lower()]
end

--- 'Bravado Buffalo STX' style label for a model
function BG.vehicleLabel(model)
    local v = BG.vehicleInfo(model)
    if v then return ((v.brand and v.brand ~= '') and (v.brand .. ' ') or '') .. (v.name or model) end
    if not BG.SERVER and type(model) == 'string' then
        local txt = GetLabelText(GetDisplayNameFromVehicleModel(joaat(model)))
        if txt and txt ~= 'NULL' then return txt end
    end
    return tostring(model)
end

--- 'car' / 'air' / 'sea' for a model name (falls back to 'car' for unlisted add-ons)
function BG.modelGarageType(model)
    local v = BG.vehicleInfo(model)
    return BG.garageTypeOf(v and v.type)
end

---------------------------------------------------------------------------------------------------
-- Vectors <-> JSON-safe tables
---------------------------------------------------------------------------------------------------
function BG.v3(t) if not t then return nil end return vec3(t.x + 0.0, t.y + 0.0, (t.z or 0) + 0.0) end
function BG.v4(t) if not t then return nil end return vec4(t.x + 0.0, t.y + 0.0, (t.z or 0) + 0.0, (t.w or t.h or 0) + 0.0) end
function BG.round(n, d) local m = 10 ^ (d or 2) return math.floor(n * m + 0.5) / m end
function BG.plain(v)
    if not v then return nil end
    return { x = BG.round(v.x), y = BG.round(v.y), z = BG.round(v.z or 0), w = v.w and BG.round(v.w) or nil }
end

---------------------------------------------------------------------------------------------------
-- GarageZones. A garage zone is { kind = 'box', coords, size, rotation } or { kind = 'poly', points = {...}, thickness }
---------------------------------------------------------------------------------------------------
--- Middle of a zone (blip and distance checks)
function BG.zoneCenter(zone)
    if not zone then return vec3(0, 0, 0) end
    if zone.kind == 'poly' then
        local x, y, z, n = 0.0, 0.0, 0.0, #zone.points
        for _, p in ipairs(zone.points) do x, y, z = x + p.x, y + p.y, z + p.z end
        return vec3(x / n, y / n, z / n)
    end
    return BG.v3(zone.coords)
end

--- Is a point inside the zone? `pad` metres of leeway (server checks use a little so lag doesn't refuse players)
function BG.inZone(zone, point, pad)
    if not zone or not point then return false end
    pad = pad or 0.0
    if zone.kind == 'poly' then
        local pts = zone.points
        local n = #pts
        if n < 3 then return false end
        local minZ, maxZ = math.huge, -math.huge
        for i = 1, n do minZ = math.min(minZ, pts[i].z); maxZ = math.max(maxZ, pts[i].z) end
        local half = (zone.thickness or Config.Creator.zoneHeight) / 2
        if point.z < minZ - half - pad or point.z > maxZ + half + pad then return false end
        -- ray casting
        local inside = false
        local j = n
        for i = 1, n do
            local a, b = pts[i], pts[j]
            if ((a.y > point.y) ~= (b.y > point.y)) and (point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x) then
                inside = not inside
            end
            j = i
        end
        if inside or pad <= 0 then return inside end
        -- near an edge counts when padding
        j = n
        for i = 1, n do
            local a, b = pts[i], pts[j]
            local dx, dy = b.x - a.x, b.y - a.y
            local len = dx * dx + dy * dy
            local t = len > 0 and math.max(0, math.min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / len)) or 0
            local px, py = a.x + t * dx - point.x, a.y + t * dy - point.y
            if px * px + py * py <= pad * pad then return true end
            j = i
        end
        return false
    end
    local c, s = zone.coords, zone.size
    local r = math.rad(-(zone.rotation or 0.0))
    local dx, dy = point.x - c.x, point.y - c.y
    local lx = dx * math.cos(r) - dy * math.sin(r)
    local ly = dx * math.sin(r) + dy * math.cos(r)
    return math.abs(lx) <= s.x / 2 + pad and math.abs(ly) <= s.y / 2 + pad and math.abs(point.z - c.z) <= s.z / 2 + pad
end

--- Copy a garage into a JSON-safe table (vectors -> {x,y,z,w}). Also normalises fields, so it is used both ways.
function BG.serialize(g)
    local zone
    if g.zone then
        if g.zone.kind == 'poly' then
            local pts = {}
            for i, p in ipairs(g.zone.points) do pts[i] = BG.plain(p) end
            zone = { kind = 'poly', points = pts, thickness = g.zone.thickness }
        else
            zone = { kind = 'box', coords = BG.plain(g.zone.coords), size = BG.plain(g.zone.size), rotation = g.zone.rotation or 0.0 }
        end
    end
    local spawns = {}
    for i, s in ipairs(g.spawns or {}) do spawns[i] = BG.plain(s) end
    local fleet = {}
    for i, f in ipairs(g.fleet or {}) do
        fleet[i] = {
            model = f.model, label = f.label, minGrade = tonumber(f.minGrade) or 0, maxGrade = tonumber(f.maxGrade), livery = tonumber(f.livery),
            extras = f.extras, plate = f.plate, fuel = tonumber(f.fuel), color1 = tonumber(f.color1), color2 = tonumber(f.color2),
            customize = f.customize == true or nil,
        }
    end
    local barriers = {}
    for _, b in ipairs(g.barriers or {}) do
        if type(b) == 'table' and type(b.model) == 'string' and b.coords then
            barriers[#barriers + 1] = { model = b.model, coords = BG.plain(b.coords) }
        end
    end
    local interior
    if type(g.interior) == 'table' and g.interior.preset then
        local bays = {}
        for i, b in ipairs(g.interior.bays or {}) do bays[i] = BG.plain(b) end
        interior = { preset = g.interior.preset, door = BG.plain(g.interior.door), entry = BG.plain(g.interior.entry), exit = BG.plain(g.interior.exit), bays = bays }
    end
    return {
        id = g.id, label = g.label, type = g.type, vehicleType = g.vehicleType, interior = interior,
        job = g.job, gang = g.gang, minGrade = tonumber(g.minGrade) or 0, requireDuty = g.requireDuty == true,
        shared = g.shared == true, enabled = g.enabled ~= false,
        zone = zone, spawns = spawns, fleet = fleet, barriers = barriers,
        blip = g.blip and { enabled = g.blip.enabled ~= false, sprite = tonumber(g.blip.sprite), color = tonumber(g.blip.color), scale = tonumber(g.blip.scale) } or nil,
    }
end

--- The reverse: tables from JSON -> vectors
function BG.deserialize(t)
    local g = BG.serialize(t) -- normalises fields
    if g.zone then
        if g.zone.kind == 'poly' then
            for i, p in ipairs(g.zone.points) do g.zone.points[i] = BG.v3(p) end
        else
            g.zone.coords, g.zone.size = BG.v3(g.zone.coords), BG.v3(g.zone.size)
        end
    end
    for i, s in ipairs(g.spawns) do g.spawns[i] = BG.v4(s) end
    for _, b in ipairs(g.barriers) do b.coords = BG.v4(b.coords) end
    if g.interior then
        g.interior.door, g.interior.entry, g.interior.exit = BG.v4(g.interior.door), BG.v4(g.interior.entry), BG.v4(g.interior.exit)
        for i, b in ipairs(g.interior.bays) do g.interior.bays[i] = BG.v4(b) end
    end
    g.vehicleType = g.vehicleType or 'car'
    g.type = g.type or 'public'
    return g
end

--- Garage id from a label: 'Legion Square Lot' -> 'legion_square_lot'
function BG.slug(text)
    local s = tostring(text or ''):lower():gsub('[^%w]+', '_'):gsub('^_+', ''):gsub('_+$', '')
    return s:sub(1, 48)
end

function BG.trimPlate(p) return (tostring(p or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

function BG.money(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return '$' .. out
end
