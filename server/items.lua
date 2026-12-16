-- Items: fake plate, plate remover (real plate back) and car contract (sell your car to a nearby player).
-- ox_inventory runs the client events in install/items.lua; the client picks the vehicle and asks the server here.

local inv = function() return GetResourceState('ox_inventory') == 'started' and exports.ox_inventory or nil end

local function hasItem(src, item)
    local i = inv()
    return i and item and (i:Search(src, 'count', item) or 0) > 0
end

--- The player's owned vehicle behind a netId, close to them
local function ownedNear(src, netId)
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return nil end
    if #(GetEntityCoords(veh) - GetEntityCoords(GetPlayerPed(src))) > 5.0 then Vehicles.notify(src, 'too_far') return nil end
    local id = Vehicles.idOf(veh)
    local row = id and DB.vehicle(id)
    local pd = Access.data(src)
    if not row or row.citizenid ~= pd.citizenid or row.job_owner then Vehicles.notify(src, 'not_yours') return nil end
    return veh, row
end

local function randomPlate()
    local chars = 'ABCDEFGHJKLMNPRSTUVWXYZ0123456789'
    for _ = 1, 20 do
        local p = ''
        for _ = 1, 8 do local n = math.random(#chars) p = p .. chars:sub(n, n) end
        if not MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? OR fakeplate = ? LIMIT 1', { p, p }) then return p end
    end
end

lib.callback.register('blaze_garages:fakeplate', function(src, netId)
    local item = Config.Items.fakeplate
    if not item or not hasItem(src, item) then return false end
    local veh, row = ownedNear(src, netId)
    if not veh then return false end
    if row.fakeplate then Vehicles.notify(src, 'already_fake') return false end
    local fake = randomPlate()
    if not fake or not inv():RemoveItem(src, item, 1) then return false end
    MySQL.update.await('UPDATE player_vehicles SET fakeplate = ? WHERE id = ?', { fake, row.id })
    Entity(veh).state:set('vehicleid', row.id, true)
    SetVehicleNumberPlateText(veh, fake)
    Keys.give(src, fake, veh)
    BG.log('fakeplate', { vehicleId = row.id, plate = row.plate, citizenid = row.citizenid, actor = src, details = 'fake ' .. fake })
    Vehicles.notify(src, 'fake_on', 'success', fake)
    return true
end)

lib.callback.register('blaze_garages:fakeplateRemove', function(src, netId)
    local item = Config.Items.fakeplateRemover
    if not item or not hasItem(src, item) then return false end
    local veh, row = ownedNear(src, netId)
    if not veh then return false end
    if not row.fakeplate then Vehicles.notify(src, 'no_fake') return false end
    MySQL.update.await('UPDATE player_vehicles SET fakeplate = NULL WHERE id = ?', { row.id })
    SetVehicleNumberPlateText(veh, row.plate)
    Keys.give(src, row.plate, veh)
    BG.log('fakeplate', { vehicleId = row.id, plate = row.plate, citizenid = row.citizenid, actor = src, details = 'removed ' .. row.fakeplate })
    Vehicles.notify(src, 'fake_off', 'success')
    return true
end)

lib.callback.register('blaze_garages:contract', function(src, netId, target, price)
    local item = Config.Items.contract
    if not item or not hasItem(src, item) then return false end
    target, price = tonumber(target), math.floor(tonumber(price) or -1)
    if not target or price < 0 or price > (Config.Items.contractMaxPrice or 10000000) then return false end
    local near = false
    for _, p in ipairs(BG.nearbyPlayers(src, 5.0)) do if p.id == target then near = true break end end
    if not near then Vehicles.notify(src, 'too_far') return false end
    local veh, row = ownedNear(src, netId)
    if not veh or not Vehicles.lock(row.id) then return false end

    local ok, res = pcall(function()
        local buyer = exports.qbx_core:GetPlayer(target)
        local seller = exports.qbx_core:GetPlayer(src)
        if not buyer or not seller then return false end
        local accepted = BG.ask(target, { header = T('contract_header'),
            content = T('contract_offer', BG.name(src), BG.vehicleLabel(row.vehicle), BG.trimPlate(row.plate), BG.money(price)) })
        if not accepted then Vehicles.notify(src, 'declined') return false end
        -- re-check: still the seller's, still has the contract
        local fresh = DB.vehicle(row.id)
        if not fresh or fresh.citizenid ~= seller.PlayerData.citizenid or not hasItem(src, item) then return false end
        if price > 0 then
            if not Money.charge(target, price, 'vehicle-purchase') then
                Vehicles.notify(target, 'no_money', 'error', BG.money(price))
                Vehicles.notify(src, 'buyer_no_money')
                return false
            end
            seller.Functions.AddMoney('bank', price, 'vehicle-sale')
        end
        MySQL.update.await('UPDATE player_vehicles SET citizenid = ?, license = ? WHERE id = ?',
            { buyer.PlayerData.citizenid, buyer.PlayerData.license, row.id })
        inv():RemoveItem(src, item, 1)
        if DoesEntityExist(veh) then Keys.give(target, GetVehicleNumberPlateText(veh), veh) end
        BG.log('contract', { vehicleId = row.id, plate = row.plate, citizenid = buyer.PlayerData.citizenid, actor = src,
            details = ('sold to %s for %s'):format(BG.name(target), BG.money(price)) })
        Vehicles.notify(src, 'sold', 'success', BG.money(price))
        Vehicles.notify(target, 'bought', 'success', BG.vehicleLabel(row.vehicle))
        return true
    end)
    Vehicles.unlock(row.id)
    return ok and res
end)
