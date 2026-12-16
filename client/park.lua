-- Parking: the driver's client reads the full vehicle props (mods, colours, extras...), gets out, and asks the
-- server to store it. The server checks everything again and saves health / fuel from the entity itself.
Park = {}

function Park.park(garageId)
    local veh = cache.vehicle
    if not veh or cache.seat ~= -1 or Menu.busy then return end
    Menu.busy = true
    local props = lib.getVehicleProperties(veh)
    local netId = NetworkGetNetworkIdFromEntity(veh)

    TaskLeaveVehicle(cache.ped, veh, 0)
    lib.waitFor(function() if not IsPedInAnyVehicle(cache.ped, false) then return true end end, nil, 3000)
    Wait(300) -- doors closing

    lib.callback.await('blaze_garages:park', false, garageId, netId, props)
    Menu.busy = false
end

exports('ParkVehicle', function() local id = Zones.current() if id then Park.park(id) end end)
