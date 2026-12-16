-- Client helpers + small events from the server

function BG.notify(key, kind, ...)
    UI.notify({ description = T(key, ...), type = kind or 'inform' })
end

function BG.pd() return QBX and QBX.PlayerData or {} end

--- Closest vehicle in front of / around the player (or the one they sit in)
function BG.closestVehicle(range)
    if cache.vehicle then return cache.vehicle end
    local veh = lib.getClosestVehicle(GetEntityCoords(cache.ped), range or 4.0, true)
    return veh
end

--- 'Fuel 80% · Engine 95% · Body 70%' as ox_lib / Lation menu metadata
function BG.healthMeta(e)
    return {
        { label = T('fuel'), value = e.fuel .. '%', progress = e.fuel },
        { label = T('engine'), value = e.engine .. '%', progress = e.engine },
        { label = T('body'), value = e.body .. '%', progress = e.body },
    }
end

function BG.carName(e)
    if e.nickname and e.nickname ~= '' then return ('%s (%s)'):format(e.nickname, e.label) end
    return e.label
end

function BG.duration(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return ('%dh %dm'):format(h, m) end
    return ('%dm'):format(math.max(1, m))
end

-- The server spawned our car: engine on, radio off
RegisterNetEvent('blaze_garages:client:spawned', function(netId, opts)
    local veh = lib.waitFor(function()
        local v = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
        if v ~= 0 and DoesEntityExist(v) then return v end
    end, nil, 5000)
    if not veh then return end
    SetVehRadioStation(veh, 'OFF')
    SetVehicleEngineOn(veh, opts and opts.engineOn == true, true, false)
end)

-- Fuel scripts with a client export (statebag ones need nothing)
RegisterNetEvent('blaze_garages:client:setFuel', function(netId, amount, res)
    local veh = lib.waitFor(function()
        local v = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
        if v ~= 0 and DoesEntityExist(v) then return v end
    end, nil, 5000)
    if not veh then return end
    pcall(function() exports[res]:SetFuel(veh, amount) end)
end)

RegisterNetEvent('blaze_garages:client:qsKeys', function(plate, model)
    pcall(function() exports['qs-vehiclekeys']:GiveKeys(plate, GetDisplayNameFromVehicleModel(model), true) end)
end)

-- Another player asks us something (give / sell a car)
lib.callback.register('blaze_garages:client:ask', function(data)
    return UI.confirm({ header = data.header, content = data.content, icon = 'car', confirm = T('accept'), cancel = T('decline') })
end)
