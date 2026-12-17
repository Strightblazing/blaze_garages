-- Interior garages (server): walk in through the door into your own copy of the interior (a routing bucket), see
-- your stored vehicles in the bays, drive one out. The cars inside are local to your client and only for show;
-- driving out goes through the normal take-out (claim, spawn, keys, saving) at the garage's spawn point outside.
Interior = {}

local inside = {}    -- src -> { garage = id, door = vec4 (where they come back out on foot) }
local buckets = {}   -- buckets we turned population off in

local function bucketFor(src) return 50000 + src end

function Interior.of(src) return inside[src] end

local function leave(src, tellClient)
    local s = inside[src]
    if not s then return nil end
    inside[src] = nil
    SetPlayerRoutingBucket(src, 0)
    if tellClient then TriggerClientEvent('blaze_garages:client:leftInterior', src, s.door) end
    return s
end
Interior.leave = leave

local function usable(g)
    local i = g and g.interior
    return i and i.entry and i.bays and #i.bays > 0
end

lib.callback.register('blaze_garages:enterInterior', function(src, garageId)
    local g = Garages.get(garageId)
    if not usable(g) then return nil end
    local ok, why = Access.can(src, g)
    if not ok then Vehicles.notify(src, why) return nil end
    local ped = GetPlayerPed(src)
    if GetVehiclePedIsIn(ped, false) ~= 0 then return nil end
    -- in through the door, or from the garage menu while standing in the zone (you come back out where you stood)
    local here = GetEntityCoords(ped)
    local door = g.interior.door
    local atDoor = door and #(here - vec3(door.x, door.y, door.z)) <= 4.0
    if not atDoor and not Access.playerInside(src, g) then Vehicles.notify(src, 'too_far') return nil end
    local back = atDoor and door or vec4(here.x, here.y, here.z, GetEntityHeading(ped))

    local list = Vehicles.listFor(src, g).here
    local max = Config.Interior.maxCars or 40
    while #list > max do list[#list] = nil end
    if #list > 0 then
        local ids = {}
        for i, e in ipairs(list) do ids[i] = e.id end
        local rows = MySQL.query.await(('SELECT id, mods FROM player_vehicles WHERE id IN (%s)'):format(('?,'):rep(#ids):sub(1, -2)), ids) or {}
        local props = {}
        for _, r in ipairs(rows) do
            local okJ, t = pcall(json.decode, r.mods or '{}')
            props[r.id] = okJ and type(t) == 'table' and t or {}
        end
        for _, e in ipairs(list) do
            e.props = props[e.id] or {}
            e.props.plate = e.plate -- the plate that's on the car (fake plate too)
        end
    end

    local b = bucketFor(src)
    if not buckets[b] then
        SetRoutingBucketPopulationEnabled(b, false)
        SetRoutingBucketEntityLockdownMode(b, 'inactive')
        buckets[b] = true
    end
    inside[src] = { garage = g.id, door = back }
    SetPlayerRoutingBucket(src, b)
    return { cars = list, back = back }
end)

lib.callback.register('blaze_garages:exitInterior', function(src)
    local s = leave(src, false)
    return s and s.door
end)

--- Drive a car out: back to the normal world, at the garage's spawn point, in the real car.
--- Returns ok, stillInside (true when it failed before leaving the interior)
lib.callback.register('blaze_garages:driveOut', function(src, id)
    local s = inside[src]
    local g = s and Garages.get(s.garage)
    if not g then return false, false end
    local ok, why = Access.can(src, g)
    if not ok then Vehicles.notify(src, why) return false, true end
    local left = false
    local res = Vehicles.takeOutRow(src, g, id, function(spawn)
        leave(src, false)
        left = true
        SetEntityCoords(GetPlayerPed(src), spawn.x, spawn.y, spawn.z + 1.0, false, false, false, false)
        Wait(300)
    end, { driveOff = true })
    return res == true, not left
end)

--- Keys for a car you walk up to inside (so key scripts let you in and start it). Only cars this garage shows you.
lib.callback.register('blaze_garages:interiorKeys', function(src, id)
    local s = inside[src]
    local g = s and Garages.get(s.garage)
    local row = g and DB.vehicle(tonumber(id) or 0)
    if not row or row.state ~= BG.State.GARAGED or not Vehicles.mayTake(src, g, row) then return false end
    if row.garage ~= g.id and Vehicles.homeOf(row) ~= g.id then return false end
    Keys.give(src, BG.trimPlate(row.fakeplate or row.plate), nil)
    return true
end)

AddEventHandler('playerDropped', function() inside[source] = nil end)

AddEventHandler('onResourceStop', function(res)
    if res ~= BG.RES then return end
    for src in pairs(inside) do leave(src, true) end
end)
