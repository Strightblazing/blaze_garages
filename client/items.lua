-- Item uses (ox_inventory 'client.event', see install/items.lua): fake plate, real plate back, car contract.
-- Local events only (AddEventHandler), so other clients can't trigger them over the network.

local function plateWork(label)
    return UI.progress({
        duration = 6000, label = label, canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'mini@repair', clip = 'fixing_a_ped' },
    })
end

local function nearVehicle()
    if cache.vehicle then BG.notify('get_out_first', 'error') return nil end
    local veh = BG.closestVehicle(3.5)
    if not veh then BG.notify('no_vehicle_near', 'error') return nil end
    return veh
end

AddEventHandler('blaze_garages:useFakePlate', function()
    if not Config.Items.fakeplate then return end
    local veh = nearVehicle()
    if not veh or not plateWork(T('fake_progress')) then return end
    lib.callback.await('blaze_garages:fakeplate', false, NetworkGetNetworkIdFromEntity(veh))
end)

AddEventHandler('blaze_garages:removeFakePlate', function()
    if not Config.Items.fakeplateRemover then return end
    local veh = nearVehicle()
    if not veh or not plateWork(T('real_progress')) then return end
    lib.callback.await('blaze_garages:fakeplateRemove', false, NetworkGetNetworkIdFromEntity(veh))
end)

AddEventHandler('blaze_garages:useContract', function()
    if not Config.Items.contract then return end
    local veh = BG.closestVehicle(4.0)
    if not veh then BG.notify('no_vehicle_near', 'error') return end
    local near = lib.callback.await('blaze_garages:nearby', false) or {}
    if #near == 0 then BG.notify('nobody_near', 'error') return end
    local buyers = {}
    for _, p in ipairs(near) do buyers[#buyers + 1] = { value = p.id, label = ('%s (%s)'):format(p.name, p.id) } end
    local res = UI.input(T('contract_header'), {
        { type = 'select', label = T('contract_buyer'), options = buyers, required = true },
        { type = 'number', label = T('contract_price'), min = 0, max = Config.Items.contractMaxPrice, required = true, default = 0 },
    })
    if not res or not res[1] then return end
    BG.notify('waiting_answer')
    lib.callback.await('blaze_garages:contract', false, NetworkGetNetworkIdFromEntity(veh), tonumber(res[1]), tonumber(res[2]) or 0)
end)

