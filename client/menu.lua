-- The garage menu: your vehicles here, your vehicles elsewhere (greyed out), job fleet, depot.
Menu = { busy = false }

local function modelOk(model)
    return IsModelInCdimage(joaat(model)) and IsModelAVehicle(joaat(model))
end

--- Does this garage have an interior you can walk into?
local function hasInside(g)
    local i = g.interior
    return g.type ~= 'depot' and i and i.entry and #(i.bays or {}) > 0
end

local function takeOut(g, e)
    if not modelOk(e.model) then BG.notify('model_missing', 'error') return end
    Menu.busy = true
    lib.callback.await('blaze_garages:takeOut', false, g.id, e.id)
    Menu.busy = false
end

--- Vehicle details: take out, preview, rename, give, (boss) return to owner
function Menu.details(g, e, parent)
    local opts = {}
    local pd = BG.pd()

    if g.type == 'depot' then
        local blocked = e.impound and e.impound.releaseIn > 0
        local desc = e.impound and T('impound_reason', e.impound.reason or '-') or nil
        if e.inWorld then desc = T('still_in_city') end
        opts[#opts + 1] = {
            title = blocked and T('on_hold_short', BG.duration(e.impound.releaseIn)) or T('pay_release', BG.money(e.fee)),
            description = desc, icon = blocked and 'lock' or 'money-bill', disabled = blocked or e.occupied,
            onSelect = function()
                if UI.confirm({ header = T('pay_release', BG.money(e.fee)), content = T('pay_confirm', BG.carName(e), e.plate, BG.money(e.fee)), icon = 'money-bill' }) then
                    takeOut(g, e)
                end
            end,
        }
    else
        opts[#opts + 1] = { title = T('take_out'), icon = 'car', disabled = not e.known and not modelOk(e.model), onSelect = function() takeOut(g, e) end }
        if hasInside(g) and not cache.vehicle then
            opts[#opts + 1] = { title = T('see_inside'), description = T('see_inside_desc'), icon = 'door-open', onSelect = function()
                Interior.enter(g.id, e.id)
            end }
        end
        if Config.Spawn.preview then
            opts[#opts + 1] = { title = T('preview'), icon = 'eye', onSelect = function()
                if Preview.show(g, e) then takeOut(g, e) else Menu.details(g, e, parent) end
            end }
        end
    end

    local owner = e.citizenid == pd.citizenid and not e.jobOwner
    if owner and Config.Rename then
        opts[#opts + 1] = { title = T('rename'), icon = 'pen', onSelect = function()
            MyCars.rename(e, function() Menu.open(g.id) end)
        end }
    end
    if owner and Config.GiveVehicle and g.type ~= 'depot' then
        opts[#opts + 1] = { title = T('give'), icon = 'handshake', onSelect = function() MyCars.give(e) end }
    end
    if g.type == 'job' and pd.job and pd.job.isboss then
        opts[#opts + 1] = { title = T('job_release'), description = T('job_release_desc'), icon = 'user-minus', onSelect = function()
            if UI.confirm({ header = T('job_release'), content = T('job_release_confirm', BG.carName(e), e.plate) }) then
                lib.callback.await('blaze_garages:jobRelease', false, g.id, e.id)
                Menu.open(g.id)
            end
        end }
    end

    UI.context({
        id = 'blaze_garages_details', title = BG.carName(e), menu = parent,
        options = opts,
    })
end

local function fleetSpawn(g, f)
    if not modelOk(f.model) then BG.notify('model_missing', 'error') return end
    Menu.busy = true
    local ok = lib.callback.await('blaze_garages:fleetSpawn', false, g.id, f.index)
    Menu.busy = false
    local m = Config.Fleet.mechanic
    if ok and f.customize and m and m.enabled and GetResourceState('blaze_mechanic') == 'started' then
        -- Blaze Mechanic, only for fleet vehicles with 'Open Customize' ticked in the creator:
        -- a couple of seconds after you get in, its Customize menu opens for this vehicle
        CreateThread(function()
            local veh = BG.waitFor(function() if cache.vehicle and cache.seat == -1 then return cache.vehicle end end, 20000) -- time to walk to it
            if not veh then return end
            Wait(m.delay or 2500)
            if cache.vehicle ~= veh or cache.seat ~= -1 or IsPauseMenuActive() then return end
            pcall(function() exports.blaze_mechanic:Customize('fleet') end)
        end)
    end
end

--- Boss: hand one of your own stored cars to the job
local function assignMenu(g)
    local list = lib.callback.await('blaze_garages:jobCandidates', false, g.id)
    if not list then return end
    local opts = {}
    for _, e in ipairs(list) do
        opts[#opts + 1] = {
            title = BG.carName(e), description = ('%s · %s'):format(e.plate, e.garageLabel), icon = 'car',
            onSelect = function()
                if UI.confirm({ header = T('job_assign'), content = T('job_assign_confirm', BG.carName(e), e.plate, g.label) }) then
                    lib.callback.await('blaze_garages:jobAssign', false, g.id, e.id)
                    Menu.open(g.id)
                end
            end,
        }
    end
    if #opts == 0 then opts[1] = { title = T('none_to_assign'), readOnly = true } end
    UI.context({ id = 'blaze_garages_assign', title = T('job_assign'), menu = 'blaze_garages_main', options = opts })
end

function Menu.open(id)
    local g = GarageZones.get(id)
    if not g or Menu.busy then return end
    Menu.busy = true
    local data = lib.callback.await('blaze_garages:list', false, id)
    Menu.busy = false
    if not data then return end

    local opts = {}
    local pd = BG.pd()

    if hasInside(g) and not cache.vehicle then
        opts[#opts + 1] = { title = T('go_inside'), description = T('go_inside_desc'), icon = 'door-open', onSelect = function() Interior.enter(g.id) end }
    end

    -- fleet (job garages)
    if #(data.fleet or {}) > 0 then
        opts[#opts + 1] = { title = T('fleet'), icon = 'shield-halved', readOnly = true }
        for _, f in ipairs(data.fleet) do
            opts[#opts + 1] = {
                title = f.label, description = f.allowed and ('%s · %s'):format(f.model, f.rank) or T('rank_only', f.rank), icon = 'car-side',
                disabled = not f.allowed, onSelect = function() fleetSpawn(g, f) end,
            }
        end
    end

    -- vehicles here
    if #data.here > 0 then
        if g.type ~= 'depot' and #(data.fleet or {}) > 0 then opts[#opts + 1] = { title = T('job_vehicles'), icon = 'warehouse', readOnly = true } end
        for _, e in ipairs(data.here) do
            local desc = e.plate
            if g.type == 'depot' then
                desc = e.impound and T('depot_line_impound', e.plate, BG.money(e.fee)) or T('depot_line', e.plate, BG.money(e.fee))
                if e.inWorld then desc = desc .. ' · ' .. T('in_city') end
            elseif not e.known then
                desc = desc .. ' · ' .. T('addon')
            end
            opts[#opts + 1] = {
                title = BG.carName(e), description = desc, icon = e.impound and 'lock' or 'car', iconColor = BG.carColor(e), arrow = true,
                metadata = BG.healthMeta(e),
                onSelect = function() Menu.details(g, e, 'blaze_garages_main') end,
            }
        end
    elseif #(data.fleet or {}) == 0 then
        opts[#opts + 1] = { title = g.type == 'depot' and T('depot_empty') or T('garage_empty'), icon = 'circle-info', readOnly = true }
    end

    -- yours, elsewhere
    if #data.elsewhere > 0 then
        opts[#opts + 1] = { title = T('elsewhere'), icon = 'map-location-dot', readOnly = true }
        local fee = data.transferFee or 0
        for _, e in ipairs(data.elsewhere) do
            local where
            if e.state == BG.State.GARAGED then where = T('stored_at', e.garageLabel)
            elseif e.out then where = T('in_city')
            else where = T('in_depot') end
            -- stored in another garage and yours: pay to have it brought here
            local movable = Config.Transfer and g.type == 'public' and e.state == BG.State.GARAGED
                and e.citizenid == pd.citizenid and not e.jobOwner
            if movable then
                opts[#opts + 1] = {
                    title = BG.carName(e), description = ('%s · %s'):format(e.plate, where), icon = 'truck-arrow-right',
                    metadata = { { label = T('transfer_here'), value = BG.money(fee) } },
                    onSelect = function()
                        if UI.confirm({ header = T('transfer_here'), icon = 'truck-arrow-right',
                            content = T('transfer_confirm', BG.carName(e), g.label, BG.money(fee)) }) then
                            if lib.callback.await('blaze_garages:transfer', false, e.id, g.id) then Menu.open(g.id) end
                        end
                    end,
                }
            else
                opts[#opts + 1] = { title = BG.carName(e), description = ('%s · %s'):format(e.plate, where), icon = 'car', disabled = true }
            end
        end
    end

    if g.type == 'job' and pd.job and pd.job.isboss then
        opts[#opts + 1] = { title = T('job_assign'), description = T('job_assign_desc'), icon = 'user-plus', onSelect = function() assignMenu(g) end }
    end
    if Config.Commands.mycars then
        opts[#opts + 1] = { title = T('my_vehicles'), icon = 'list', onSelect = function() MyCars.open() end }
    end

    UI.context({ id = 'blaze_garages_main', title = g.label, options = opts })
end

exports('OpenGarage', function(id) Menu.open(id or GarageZones.current()) end)
