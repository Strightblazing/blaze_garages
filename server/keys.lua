-- Vehicle keys and fuel, through whichever resource runs (Config.Keys / Config.Fuel).
Keys = {}

local KEYS = {
    { res = 'samy_vehiclekeys', give = function(src, plate) exports.samy_vehiclekeys:AddKey(src, plate) end },
    { res = 'qbx_vehiclekeys', give = function(src, _, veh) exports.qbx_vehiclekeys:GiveKeys(src, veh) end },
    { res = 'qs-vehiclekeys', give = function(src, plate, veh)
        TriggerClientEvent('blaze_garages:client:qsKeys', src, plate, GetEntityModel(veh))
    end },
    { res = 'wasabi_carlock', give = function(src, plate) exports.wasabi_carlock:GiveKey(src, plate) end },
    { res = 'MrNewbVehicleKeys', give = function(src, plate) exports.MrNewbVehicleKeys:GiveKeysByPlate(src, plate) end },
}

--- Give the player keys to a vehicle (plate = the plate on the car right now)
function Keys.give(src, plate, veh)
    if Config.Keys == false then return end
    plate = BG.trimPlate(plate)
    if Config.Keys == 'custom' then
        local ok, err = pcall(Config.CustomKeys, src, plate, veh)
        if not ok then print(('^1[%s]^7 Config.CustomKeys failed: %s'):format(BG.RES, err)) end
        return
    end
    for _, k in ipairs(KEYS) do
        if (Config.Keys == 'auto' or Config.Keys == k.res) and GetResourceState(k.res) == 'started' then
            local ok, err = pcall(k.give, src, plate, veh)
            if not ok then print(('^3[%s]^7 Giving keys with %s failed: %s'):format(BG.RES, k.res, err)) end
            return
        end
    end
end

-- Fuel ---------------------------------------------------------------------------------------------
local FUEL = { 'LegacyFuel', 'cdn-fuel', 'ps-fuel', 'lj-fuel', 'okokGasStation', 'ti_fuel', 'x-fuel' }

--- Tank % of a spawned vehicle (statebag first: Blaze Fuel, ox_fuel and most Qbox fuel scripts keep it there)
function Keys.getFuel(veh)
    local v = tonumber(Entity(veh).state.fuel)
    return v and math.max(0, math.min(100, v)) or nil
end

--- Set the tank % right after a spawn. The statebag is enough for statebag fuel scripts; others get their export
--- called by the driver's client (fuel exports are client side).
function Keys.setFuel(veh, amount, src)
    amount = math.max(0.0, math.min(100.0, tonumber(amount) or 100.0)) + 0.0
    Entity(veh).state:set('fuel', amount, true)
    if Config.Fuel == 'statebag' or not src then return end
    local res
    if Config.Fuel == 'auto' then
        for _, r in ipairs(FUEL) do if GetResourceState(r) == 'started' then res = r break end end
    elseif type(Config.Fuel) == 'string' and GetResourceState(Config.Fuel) == 'started' then
        res = Config.Fuel
    end
    if res then TriggerClientEvent('blaze_garages:client:setFuel', src, NetworkGetNetworkIdFromEntity(veh), amount, res) end
end
