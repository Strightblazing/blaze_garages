-- Client helpers + small events from the server

function BG.notify(key, kind, ...)
    UI.notify({ description = T(key, ...), type = kind or 'inform' })
end

function BG.pd() return QBX and QBX.PlayerData or {} end

--- Wait until cb returns a value (or `timeout` ms pass: then nil, no error like lib.waitFor)
function BG.waitFor(cb, timeout)
    local ok, res = pcall(lib.waitFor, cb, nil, timeout or 5000)
    return ok and res or nil
end

--- Closest vehicle in front of / around the player (or the one they sit in)
function BG.closestVehicle(range)
    if cache.vehicle then return cache.vehicle end
    local veh = lib.getClosestVehicle(GetEntityCoords(cache.ped), range or 4.0, true)
    return veh
end

--- 'Fuel 80% · Engine 95% · Body 70%' as ox_lib / Lation menu metadata
function BG.healthMeta(e)
    local meta = {
        { label = T('fuel'), value = e.fuel .. '%', progress = e.fuel },
        { label = T('engine'), value = e.engine .. '%', progress = e.engine },
        { label = T('body'), value = e.body .. '%', progress = e.body },
    }
    if e.dirt then meta[#meta + 1] = { label = T('dirt'), value = BG.dirtText(e.dirt) } end
    if (e.tyres or 0) > 0 then meta[#meta + 1] = { label = T('tyres'), value = T('tyres_burst', e.tyres) } end
    return meta
end

--- 0-100 -> 'Clean' / 'Dusty' / 'Dirty' / 'Filthy'
function BG.dirtText(pct)
    if pct < 15 then return T('dirt_clean') elseif pct < 45 then return T('dirt_dusty') elseif pct < 75 then return T('dirt_dirty') end
    return T('dirt_filthy')
end

--- 'Good' / 'Worn' / 'Needs repair' with a colour for an engine / body percentage
function BG.conditionText(pct)
    if pct < 30 then return T('cond_repair'), UI.Color.red elseif pct < 60 then return T('cond_worn'), UI.Color.orange end
    return T('cond_good'), UI.Color.green
end

--- Colour for a vehicle row: its worst part (engine or body); red when impounded or with burst tyres
function BG.carColor(e)
    if e.impound or (e.tyres or 0) > 0 then return UI.Color.red end
    return UI.pctColor(math.min(e.engine or 100, e.body or 100))
end

--- Colour for a dirt level
function BG.dirtColor(pct)
    if pct < 45 then return UI.Color.green elseif pct < 75 then return UI.Color.orange end
    return UI.Color.red
end

function BG.carName(e)
    if e.nickname and e.nickname ~= '' then return ('%s (%s)'):format(e.nickname, e.label) end
    return e.label
end

--- unix time -> '5m ago' / '3h ago' / '2d ago' (server and client clocks can differ a little)
function BG.ago(t)
    local d = math.max(0, GetCloudTimeAsInt() - (tonumber(t) or 0))
    if d < 3600 then return T('ago_m', math.max(1, math.floor(d / 60))) end
    if d < 86400 then return T('ago_h', math.floor(d / 3600)) end
    return T('ago_d', math.floor(d / 86400))
end

--- metres -> '350 m' / '2.4 km'
function BG.distance(m)
    if m < 1000 then return ('%d m'):format(math.floor(m / 10 + 0.5) * 10) end
    return ('%.1f km'):format(m / 1000)
end

function BG.duration(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return ('%dh %dm'):format(h, m) end
    return ('%dm'):format(math.max(1, m))
end

-- The server spawned our car: engine on, radio off
RegisterNetEvent('blaze_garages:client:spawned', function(netId, opts)
    local veh = BG.waitFor(function()
        local v = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
        if v ~= 0 and DoesEntityExist(v) then return v end
    end, 5000)
    if not veh then return end
    SetVehRadioStation(veh, 'OFF')
    SetVehicleEngineOn(veh, opts and opts.engineOn == true, true, false)
end)

-- Fuel scripts with a client export (statebag ones need nothing)
RegisterNetEvent('blaze_garages:client:setFuel', function(netId, amount, res)
    local veh = BG.waitFor(function()
        local v = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
        if v ~= 0 and DoesEntityExist(v) then return v end
    end, 5000)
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
