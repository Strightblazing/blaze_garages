-- Starter garages: the standard Qbox garage locations. Added to the database once, on the first start, when
-- Config.StarterGarages is true. After that they are ordinary garages: edit or delete them in /garagecreator.
-- Each entry: the access point (where players stand) and a spawn point. The zone is a box that covers both.

local P = 'public'
local list = {
    -- id, label, type, vehicle type, access point, spawn, extra
    { 'motelgarage', 'Motel Parking', P, 'car', vec4(275.58, -344.74, 45.17, 70.0), vec4(271.26, -342.32, 44.7, 159.97) },
    { 'sapcounsel', 'San Andreas Parking', P, 'car', vec4(-330.67, -781.12, 33.96, 40.46), vec4(-337.11, -775.34, 33.56, 132.09) },
    { 'spanishave', 'Spanish Ave Parking', P, 'car', vec4(-1160.46, -741.04, 19.95, 41.26), vec4(-1165.38, -747.65, 18.94, 40.45) },
    { 'caears24', 'Caears 24 Parking', P, 'car', vec4(68.08, 13.15, 69.21, 160.44), vec4(72.61, 11.72, 68.47, 157.59) },
    { 'littleseoul', 'Little Seoul Parking', P, 'car', vec4(-463.51, -808.2, 30.54, 0.0), vec4(-472.24, -813.61, 30.3, 179.88) },
    { 'lagunapi', 'Laguna Parking', P, 'car', vec4(363.85, 297.97, 103.5, 341.39), vec4(367.41, 297.02, 103.2, 341.08) },
    { 'airportp', 'Airport Parking', P, 'car', vec4(-796.07, -2023.26, 9.17, 55.18), vec4(-793.35, -2020.62, 8.51, 58.42) },
    { 'beachp', 'Beach Parking', P, 'car', vec4(-1184.21, -1509.65, 4.65, 303.72), vec4(-1184.4, -1501.88, 4.39, 214.7) },
    { 'themotorhotel', 'The Motor Hotel Parking', P, 'car', vec4(1137.77, 2663.54, 37.9, 0.0), vec4(1137.56, 2674.19, 38.17, 359.95) },
    { 'liqourparking', 'Liquor Parking', P, 'car', vec4(960.68, 3609.32, 32.98, 268.97), vec4(960.48, 3605.71, 32.98, 87.09) },
    { 'shoreparking', 'Shore Parking', P, 'car', vec4(1726.9, 3710.38, 34.26, 22.54), vec4(1728.65, 3714.85, 34.18, 21.26) },
    { 'haanparking', 'Bell Farms Parking', P, 'car', vec4(78.34, 6418.74, 31.28, 0.0), vec4(70.71, 6425.16, 30.92, 68.5) },
    { 'dumbogarage', 'Dumbo Private Parking', P, 'car', vec4(157.26, -3240.0, 7.0, 0.0), vec4(165.32, -3236.1, 5.93, 268.5) },
    { 'pillboxgarage', 'Pillbox Garage Parking', P, 'car', vec4(218.66, -804.08, 30.75, 65.69), vec4(229.33, -805.01, 30.54, 156.79) },

    { 'intairport', 'Airport Hangar', P, 'air', vec4(-1025.34, -3017.0, 13.95, 331.99), vec4(-979.2, -2995.51, 13.95, 52.19) },
    { 'higginsheli', 'Higgins Helitours', P, 'air', vec4(-722.12, -1472.74, 5.0, 140.0), vec4(-724.83, -1443.89, 5.0, 140.0) },
    { 'airsshores', 'Sandy Shores Hangar', P, 'air', vec4(1757.74, 3296.13, 41.15, 142.6), vec4(1740.88, 3278.99, 41.09, 189.46) },

    { 'lsymc', 'LSYMC Boathouse', P, 'sea', vec4(-794.64, -1510.89, 1.6, 201.55), vec4(-793.58, -1501.4, 0.12, 111.5) },
    { 'paleto', 'Paleto Boathouse', P, 'sea', vec4(-277.4, 6637.01, 7.5, 40.51), vec4(-289.2, 6637.96, 1.01, 45.5) },
    { 'millars', 'Millars Boathouse', P, 'sea', vec4(1299.02, 4216.42, 33.91, 166.8), vec4(1296.78, 4203.76, 30.12, 169.03) },

    { 'police', 'Mission Row PD Garage', 'job', 'car', vec4(454.6, -1017.4, 28.4, 0.0), vec4(438.4, -1018.3, 27.7, 90.0), {
        job = 'police', minGrade = 0, requireDuty = true, shared = true, blip = false,
        fleet = {
            { model = 'police', label = 'Patrol Car', minGrade = 0, plate = 'LSPD', fuel = 100 },
            { model = 'police2', label = 'Interceptor', minGrade = 1, plate = 'LSPD', fuel = 100 },
            { model = 'police3', label = 'Patrol SUV', minGrade = 1, plate = 'LSPD', fuel = 100 },
            { model = 'policeb', label = 'Police Bike', minGrade = 2, plate = 'LSPD', fuel = 100 },
        },
    } },

    { 'ballas', 'Ballas', 'gang', 'car', vec4(98.5, -1954.49, 20.84, 0.0), vec4(98.5, -1954.49, 20.75, 335.73), { gang = 'ballas', shared = true, blip = false } },
    { 'families', 'La Familia', 'gang', 'car', vec4(-811.65, 187.49, 72.48, 0.0), vec4(-818.43, 184.97, 72.28, 107.85), { gang = 'families', shared = true, blip = false } },
    { 'lostmc', 'Lost MC', 'gang', 'car', vec4(957.25, -129.63, 74.39, 0.0), vec4(957.25, -129.63, 74.39, 199.21), { gang = 'lostmc', shared = true, blip = false } },
    { 'cartel', 'Cartel', 'gang', 'car', vec4(1407.18, 1118.04, 114.84, 0.0), vec4(1407.18, 1118.04, 114.84, 88.34), { gang = 'cartel', shared = true, blip = false } },

    { 'impoundlot', 'Impound Lot', 'depot', 'car', vec4(400.45, -1630.87, 29.29, 228.88), vec4(407.2, -1645.58, 29.31, 228.28) },
    { 'airdepot', 'Air Depot', 'depot', 'air', vec4(-1244.35, -3391.39, 13.94, 59.26), vec4(-1269.03, -3376.7, 13.94, 330.32) },
    { 'seadepot', 'LSYMC Depot', 'depot', 'sea', vec4(-772.71, -1431.11, 1.6, 48.03), vec4(-729.77, -1355.49, 1.19, 142.5) },
}

--- Box zone covering the access point and the spawn point
local function boxFor(access, spawn, vehicleType)
    local width = Config.Creator.boxSize[vehicleType] or 12.0
    local dx, dy = spawn.x - access.x, spawn.y - access.y
    local dist = math.sqrt(dx * dx + dy * dy)
    local rotation = dist > 0.5 and math.deg(math.atan(-dx, dy)) or access.w
    local height = math.max(Config.Creator.zoneHeight, math.abs(spawn.z - access.z) + 4.0)
    return {
        kind = 'box',
        coords = vec3((access.x + spawn.x) / 2, (access.y + spawn.y) / 2, (access.z + spawn.z) / 2),
        size = vec3(width, dist + width, height),
        rotation = BG.round(rotation % 360, 2),
    }
end

--- The starter garages as garage tables
function BG.starterGarages()
    local out = {}
    for _, e in ipairs(list) do
        local id, label, gtype, vtype, access, spawn, extra = table.unpack(e)
        extra = extra or {}
        local bdef = Config.Creator.blip[gtype == 'depot' and 'depot' or vtype]
        out[#out + 1] = {
            id = id, label = label, type = gtype, vehicleType = vtype,
            job = extra.job, gang = extra.gang, minGrade = extra.minGrade or 0, requireDuty = extra.requireDuty == true,
            shared = extra.shared == true, enabled = true,
            zone = boxFor(access, spawn, vtype),
            spawns = { spawn },
            fleet = extra.fleet or {},
            blip = { enabled = extra.blip ~= false, sprite = bdef.sprite, color = bdef.color, scale = bdef.scale },
        }
    end
    return out
end
