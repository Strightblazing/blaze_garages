-- "My vehicles": every car you own and where it is, with waypoint, transfer, rename and give.
MyCars = {}

local STATUS_ICON = { stored = 'warehouse', out = 'road', depot = 'truck-pickup', impounded = 'lock' }

function MyCars.rename(e, after)
    local res = UI.input(T('rename'), { { type = 'input', label = T('rename_label'), default = e.nickname or '', max = Config.RenameMaxLength } })
    if not res then return end
    if lib.callback.await('blaze_garages:rename', false, e.id, res[1] or '') then BG.notify('renamed', 'success') end
    if after then after() end
end

function MyCars.give(e)
    local near = lib.callback.await('blaze_garages:nearby', false) or {}
    if #near == 0 then BG.notify('nobody_near', 'error') return end
    local opts = {}
    for _, p in ipairs(near) do
        opts[#opts + 1] = { title = p.name, description = T('player_id', p.id), icon = 'user', onSelect = function()
            if UI.confirm({ header = T('give'), content = T('give_confirm', BG.carName(e), e.plate, p.name) }) then
                BG.notify('waiting_answer')
                lib.callback.await('blaze_garages:give', false, e.id, p.id)
            end
        end }
    end
    UI.context({ id = 'blaze_garages_give', title = T('give'), options = opts })
end

local function transfer(e)
    local targets, fee = lib.callback.await('blaze_garages:transferTargets', false, e.id)
    if not targets or #targets == 0 then BG.notify('no_targets', 'error') return end
    local function move(t)
        if UI.confirm({ header = T('transfer'), icon = 'truck-arrow-right', content = T('transfer_confirm', BG.carName(e), t.label, BG.money(fee)) }) then
            lib.callback.await('blaze_garages:transfer', false, e.id, t.id)
        end
    end

    -- nearest first, with the distance
    local me = GetEntityCoords(cache.ped)
    for _, t in ipairs(targets) do
        local g = GarageZones.get(t.id)
        t.dist = g and g.zone and #(me - BG.zoneCenter(g.zone)) or math.huge
    end
    table.sort(targets, function(a, b) return a.dist < b.dist end)

    -- pinned on top: the garage you stand in, else the nearest one
    local opts = {}
    local hereId = GarageZones.current()
    local pinned
    for _, t in ipairs(targets) do if t.id == hereId then pinned = t break end end
    if pinned then
        opts[#opts + 1] = { title = T('transfer_here'), description = ('%s · %s'):format(pinned.label, T('fee', BG.money(fee))),
            icon = 'location-dot', iconColor = UI.Color.green, onSelect = function() move(pinned) end }
    elseif targets[1] and targets[1].dist < math.huge then
        local t = targets[1]
        opts[#opts + 1] = { title = T('transfer_nearest'), description = ('%s · %s · %s'):format(t.label, BG.distance(t.dist), T('fee', BG.money(fee))),
            icon = 'location-dot', iconColor = UI.Color.green, onSelect = function() move(t) end }
    end
    for _, t in ipairs(targets) do
        opts[#opts + 1] = { title = t.label, description = t.dist < math.huge and ('%s · %s'):format(BG.distance(t.dist), T('fee', BG.money(fee))) or T('fee', BG.money(fee)),
            icon = 'warehouse', onSelect = function() move(t) end }
    end
    UI.context({ id = 'blaze_garages_transfer', title = T('transfer'), menu = 'blaze_garages_car', options = opts })
end

local function waypoint(e)
    local g = GarageZones.get(e.garage)
    if not g then BG.notify('no_waypoint', 'error') return end
    local c = BG.zoneCenter(g.zone)
    SetNewWaypoint(c.x, c.y)
    BG.notify('waypoint_set', 'success', g.label)
end

local function carMenu(e)
    local opts = {}
    local where
    if e.status == 'stored' then where = T('stored_at', e.garageLabel)
    elseif e.status == 'out' then where = T('in_city')
    elseif e.status == 'impounded' then where = T('impounded_at', e.garageLabel)
    else where = T('depot_at', e.garageLabel) end
    opts[#opts + 1] = { title = where, description = e.plate, icon = STATUS_ICON[e.status] or 'car', metadata = BG.healthMeta(e), readOnly = true }
    if e.impound then
        opts[#opts + 1] = { title = T('impound_reason', e.impound.reason or '-'),
            description = e.impound.releaseIn > 0 and T('on_hold_short', BG.duration(e.impound.releaseIn)) or nil, icon = 'gavel', readOnly = true }
    end
    if e.status ~= 'out' then
        opts[#opts + 1] = { title = T('set_waypoint'), icon = 'location-dot', onSelect = function() waypoint(e) end }
    end
    if e.jobOwner then
        opts[#opts + 1] = { title = T('job_owned', e.jobOwner), icon = 'shield-halved', readOnly = true }
    else
        if e.status == 'stored' and Config.Transfer then
            opts[#opts + 1] = { title = T('transfer'), description = T('transfer_desc'), icon = 'right-left', onSelect = function() transfer(e) end }
        end
        if Config.Rename then
            opts[#opts + 1] = { title = T('rename'), icon = 'pen', onSelect = function() MyCars.rename(e, MyCars.open) end }
        end
        if e.status == 'stored' and Config.GiveVehicle then
            opts[#opts + 1] = { title = T('give'), icon = 'handshake', onSelect = function() MyCars.give(e) end }
        end
    end
    UI.context({ id = 'blaze_garages_car', title = BG.carName(e), menu = 'blaze_garages_mycars', options = opts })
end

function MyCars.open()
    local list = lib.callback.await('blaze_garages:myCars', false) or {}
    local opts = {}
    for _, e in ipairs(list) do
        local where
        if e.status == 'stored' then where = e.garageLabel
        elseif e.status == 'out' then where = T('in_city')
        elseif e.status == 'impounded' then where = T('impounded_short')
        else where = T('in_depot') end
        opts[#opts + 1] = {
            title = BG.carName(e), description = ('%s · %s'):format(e.plate, where),
            icon = STATUS_ICON[e.status] or 'car', arrow = true, onSelect = function() carMenu(e) end,
        }
    end
    if #opts == 0 then opts[1] = { title = T('no_vehicles'), icon = 'circle-info', readOnly = true } end
    UI.context({ id = 'blaze_garages_mycars', title = T('my_vehicles'), options = opts })
end

if Config.Commands.mycars then
    RegisterCommand(Config.Commands.mycars, function() MyCars.open() end, false)
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.mycars, 'Blaze Garages: where are my vehicles')
end

exports('OpenMyVehicles', MyCars.open)
