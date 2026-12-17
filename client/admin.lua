-- Admin menu (/garageadmin): find vehicles, fix or delete them, players' vehicles, give a vehicle, overview,
-- cleanup and logs. The server checks the admin ace on every call; this file only draws the menus.
local Admin = {}
local C = UI.Color

local STATUS = {
    stored = { 'admin_status_stored', C.green, 'warehouse' },
    out = { 'admin_status_out', C.blue, 'road' },
    depot = { 'admin_status_depot', C.orange, 'truck-pickup' },
    impounded = { 'admin_status_impounded', C.red, 'gavel' },
    lost = { 'admin_status_lost', C.red, 'circle-question' },
}

local function statusText(e)
    local s = STATUS[e.status] or STATUS.lost
    local text = T(s[1])
    if e.status == 'stored' then text = text .. ' · ' .. (e.garageLabel or '-') end
    return text, s[2], s[3]
end

---------------------------------------------------------------------------------------------------
-- One vehicle
---------------------------------------------------------------------------------------------------
local function act(e, action, arg, after)
    local ok = lib.callback.await('blaze_garages:admin:action', false, e.id, action, arg)
    if after then after(ok) end
    return ok
end

local function pickGarage(e, after)
    local all = GarageZones.all()
    local list = {}
    for id, g in pairs(all) do
        if g.type ~= 'depot' and g.vehicleType == BG.modelGarageType(e.model) then list[#list + 1] = g end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    local opts = {}
    for _, g in ipairs(list) do
        opts[#opts + 1] = { title = g.label, description = g.id, icon = 'warehouse', onSelect = function()
            act(e, 'store', g.id, function() after() end)
        end }
    end
    UI.context({ id = 'blaze_garages_admin_garage', title = T('admin_store'), menu = 'blaze_garages_admin_vehicle', options = opts })
end

function Admin.vehicle(id, parent)
    local e = lib.callback.await('blaze_garages:admin:vehicle', false, id)
    if not e then BG.notify('admin_gone', 'error') return end
    local reopen = function() Admin.vehicle(id, parent) end
    local status, sColor, sIcon = statusText(e)
    local opts = {
        { title = BG.carName(e), description = ('%s%s · id %s'):format(e.plate, e.plate ~= e.realPlate and (' (' .. e.realPlate .. ')') or '', e.id),
            icon = 'car', iconColor = BG.carColor(e), metadata = BG.healthMeta(e), readOnly = true },
        { title = status, description = T('admin_owner', e.owner, e.citizenid or '-') .. (e.jobOwner and (' · ' .. T('admin_job', e.jobOwner)) or ''),
            icon = sIcon, iconColor = sColor, readOnly = true },
    }
    if e.hold then
        opts[#opts + 1] = { title = T('impound_reason', e.hold.reason or '-'), description = ('%s · %s'):format(e.hold.officer or '-', BG.money(e.hold.fee or 0)),
            icon = 'gavel', readOnly = true }
    end

    if e.inWorld then
        opts[#opts + 1] = { title = T('admin_goto'), icon = 'person-walking-arrow-right', onSelect = function()
            local c = lib.callback.await('blaze_garages:admin:coords', false, e.id)
            if c then SetEntityCoords(cache.ped, c.x, c.y, c.z + 2.0, false, false, false, false) end
        end }
        opts[#opts + 1] = { title = T('admin_bring'), icon = 'magnet', onSelect = function() act(e, 'bring', nil, reopen) end }
    else
        opts[#opts + 1] = { title = T('admin_spawn'), description = T('admin_spawn_desc'), icon = 'car-side', onSelect = function()
            act(e, 'spawn')
        end }
    end
    opts[#opts + 1] = { title = T('admin_store'), description = T('admin_store_desc'), icon = 'warehouse', arrow = true,
        onSelect = function() pickGarage(e, reopen) end }
    if e.status ~= 'depot' and e.status ~= 'impounded' then
        opts[#opts + 1] = { title = T('admin_depot'), icon = 'truck-pickup', onSelect = function() act(e, 'depot', nil, reopen) end }
    end
    if e.hold then
        opts[#opts + 1] = { title = T('fix_clearhold'), icon = 'unlock', onSelect = function() act(e, 'clearhold', nil, reopen) end }
    end
    opts[#opts + 1] = { title = T('admin_repair'), description = T('admin_repair_desc'), icon = 'wrench', onSelect = function() act(e, 'repair', nil, reopen) end }
    opts[#opts + 1] = { title = T('admin_keys'), icon = 'key', onSelect = function() act(e, 'keys') end }
    opts[#opts + 1] = { title = T('admin_owner_change'), icon = 'user-pen', onSelect = function()
        local r = UI.input(T('admin_owner_change'), { { type = 'input', label = T('admin_target'), description = T('admin_target_desc'), required = true } })
        if r and r[1] then act(e, 'owner', r[1], reopen) else reopen() end
    end }
    opts[#opts + 1] = { title = T('admin_plate_change'), icon = 'id-card', onSelect = function()
        local r = UI.input(T('admin_plate_change'), { { type = 'input', label = T('admin_new_plate'), default = e.realPlate, required = true, min = 1, max = 8 } })
        if r and r[1] then act(e, 'plate', r[1], reopen) else reopen() end
    end }
    opts[#opts + 1] = { title = T('admin_logs_vehicle'), icon = 'scroll', arrow = true, onSelect = function()
        Admin.logs(e.realPlate, 'blaze_garages_admin_vehicle')
    end }
    opts[#opts + 1] = { title = T('admin_delete'), description = T('admin_delete_desc'), icon = 'trash', iconColor = C.red, onSelect = function()
        local r = UI.input(T('admin_delete'), {
            { type = 'input', label = T('admin_delete_type', e.realPlate), description = T('admin_delete_warn'), required = true },
        }, { submitText = T('admin_delete') })
        if not r or not r[1] then return reopen() end
        if not act(e, 'delete', r[1]) then reopen() end
    end }

    UI.context({ id = 'blaze_garages_admin_vehicle', title = T('admin_vehicle'), menu = parent, headerIcon = 'fas fa-car', options = opts })
end

--- A list of vehicles (search result / a player's vehicles)
local function vehicleList(list, title, id, parent)
    local opts = {}
    for _, e in ipairs(list) do
        local status, sColor = statusText(e)
        opts[#opts + 1] = {
            title = BG.carName(e), description = ('%s · %s · %s'):format(e.plate, e.owner or '-', status),
            icon = 'car', iconColor = sColor, arrow = true,
            onSelect = function() Admin.vehicle(e.id, id) end,
        }
    end
    if #opts == 0 then opts[1] = { title = T('admin_nothing'), icon = 'circle-info', readOnly = true } end
    UI.context({ id = id, title = title, menu = parent, headerIcon = 'fas fa-magnifying-glass', options = opts })
end

---------------------------------------------------------------------------------------------------
-- Main sections
---------------------------------------------------------------------------------------------------
function Admin.search()
    local r = UI.input(T('admin_search'), { { type = 'input', label = T('admin_search_label'), description = T('admin_search_desc'), required = true, min = 2 } })
    if not r or not r[1] then return Admin.open() end
    local list = lib.callback.await('blaze_garages:admin:search', false, r[1])
    if not list then return end
    vehicleList(list, T('admin_results', #list, r[1]), 'blaze_garages_admin_results', 'blaze_garages_admin')
end

function Admin.players()
    local players = lib.callback.await('blaze_garages:admin:players', false)
    if not players then return end
    local opts = {}
    for _, p in ipairs(players) do
        opts[#opts + 1] = { title = ('[%d] %s'):format(p.id, p.name), description = p.citizenid, icon = 'users', arrow = true, onSelect = function()
            local list = lib.callback.await('blaze_garages:admin:playerVehicles', false, p.citizenid) or {}
            vehicleList(list, p.name, 'blaze_garages_admin_pv', 'blaze_garages_admin_players')
        end }
    end
    UI.context({ id = 'blaze_garages_admin_players', title = T('admin_players'), menu = 'blaze_garages_admin', headerIcon = 'fas fa-users', options = opts })
end

function Admin.give()
    local garages = { { value = '', label = T('admin_give_default') } }
    local list = {}
    for id, g in pairs(GarageZones.all()) do if g.type ~= 'depot' and g.type ~= 'property' then list[#list + 1] = { value = id, label = g.label } end end
    table.sort(list, function(a, b) return a.label < b.label end)
    for _, g in ipairs(list) do garages[#garages + 1] = g end
    local r = UI.input(T('admin_give'), {
        { type = 'input', label = T('admin_target'), description = T('admin_target_desc'), required = true },
        { type = 'input', label = T('admin_model'), description = T('admin_model_desc'), required = true },
        { type = 'select', label = T('admin_garage'), options = garages, default = '' },
    })
    if not r or not r[1] or not r[2] then return Admin.open() end
    local model = tostring(r[2]):lower():gsub('%s', '')
    if not IsModelInCdimage(joaat(model)) or not IsModelAVehicle(joaat(model)) then BG.notify('model_missing', 'error') return Admin.give() end
    lib.callback.await('blaze_garages:admin:give', false, r[1], model, r[3] ~= '' and r[3] or nil)
    Admin.open()
end

function Admin.overview()
    local d = lib.callback.await('blaze_garages:admin:overview', false)
    if not d then return end
    local c = d.counts
    local opts = {
        { title = T('admin_total', c.total), icon = 'chart-simple', readOnly = true, metadata = {
            { label = T('admin_status_stored'), value = c.stored },
            { label = T('admin_status_out'), value = ('%d (%d %s)'):format(c.out, c.inWorld, T('admin_in_world')) },
            { label = T('admin_status_depot'), value = c.depot },
            { label = T('admin_holds'), value = c.holds },
        } },
    }
    local TYPE_COLOR = { public = C.blue, job = C.police, gang = C.purple, depot = C.orange, property = C.teal, unknown = C.red }
    for _, g in ipairs(d.garages) do
        opts[#opts + 1] = {
            title = g.label, description = ('%s · %s'):format(g.id, g.type), icon = 'warehouse', iconColor = g.enabled == false and C.grey or TYPE_COLOR[g.type],
            metadata = { { label = T('admin_stored_here'), value = g.count } }, readOnly = true,
        }
    end
    UI.context({ id = 'blaze_garages_admin_overview', title = T('admin_overview'), menu = 'blaze_garages_admin', headerIcon = 'fas fa-chart-simple', options = opts })
end

local CLEAN = {
    { kind = 'lost', icon = 'truck-pickup' },
    { kind = 'holds', icon = 'unlock' },
    { kind = 'orphans', icon = 'user-minus' },
    { kind = 'models', icon = 'skull' },
}

--- Models this game doesn't have (the server can't tell; the admin's client checks the list)
local function missingModels()
    local all = lib.callback.await('blaze_garages:admin:models', false) or {}
    local missing, count = {}, 0
    for _, m in ipairs(all) do
        local h = joaat(m.model)
        if not IsModelInCdimage(h) or not IsModelAVehicle(h) then
            missing[#missing + 1] = m.model
            count = count + m.count
        end
    end
    return missing, count
end

function Admin.cleanup()
    local opts = {}
    for _, c in ipairs(CLEAN) do
        opts[#opts + 1] = { title = T('admin_clean_' .. c.kind), description = T('admin_clean_' .. c.kind .. '_desc'), icon = c.icon, onSelect = function()
            local n, models
            if c.kind == 'models' then models, n = missingModels() else n = lib.callback.await('blaze_garages:admin:cleanCount', false, c.kind) or 0 end
            if n == 0 then BG.notify('admin_clean_none', 'inform') return Admin.cleanup() end
            local content = T('admin_clean_confirm', n)
            if models then content = content .. '\n\n' .. table.concat(models, ', ') end
            if UI.confirm({ header = T('admin_clean_' .. c.kind), content = content, icon = c.icon, iconColor = C.red }) then
                lib.callback.await('blaze_garages:admin:clean', false, c.kind, models)
            end
            Admin.cleanup()
        end }
    end
    UI.context({ id = 'blaze_garages_admin_cleanup', title = T('admin_cleanup'), menu = 'blaze_garages_admin', headerIcon = 'fas fa-broom', options = opts })
end

local LOG_COLOR = { park = C.green, takeout = C.blue, impound = C.red, release = C.gold, transfer = C.orange, give = C.teal, contract = C.gold }

function Admin.logs(plate, parent)
    local rows = lib.callback.await('blaze_garages:admin:logs', false, plate)
    if not rows then return end
    local opts = {}
    for _, r in ipairs(rows) do
        local color = LOG_COLOR[r.action] or (tostring(r.action):find('^admin') and C.purple) or C.grey
        opts[#opts + 1] = {
            title = ('%s · %s'):format(r.action, r.plate or '-'), description = ('%s%s'):format(r.actor or '-', r.details and (' · ' .. r.details) or ''),
            icon = 'scroll', iconColor = color, readOnly = true,
            metadata = r.at and { { label = T('admin_when'), value = BG.ago(r.at) } } or nil,
        }
    end
    if #opts == 0 then opts[1] = { title = T('admin_nothing'), icon = 'circle-info', readOnly = true } end
    UI.context({ id = 'blaze_garages_admin_logs', title = plate and T('admin_logs_for', plate) or T('admin_logs'), menu = parent or 'blaze_garages_admin',
        headerIcon = 'fas fa-scroll', options = opts })
end

function Admin.open()
    UI.context({
        id = 'blaze_garages_admin', title = T('admin_title'), headerIcon = 'fas fa-shield-halved',
        options = {
            { title = T('admin_search'), description = T('admin_search_desc'), icon = 'magnifying-glass', onSelect = Admin.search },
            { title = T('admin_players'), description = T('admin_players_desc'), icon = 'users', arrow = true, onSelect = Admin.players },
            { title = T('admin_give'), description = T('admin_give_desc'), icon = 'gift', onSelect = Admin.give },
            { title = T('admin_overview'), description = T('admin_overview_desc'), icon = 'chart-simple', arrow = true, onSelect = Admin.overview },
            { title = T('admin_cleanup'), description = T('admin_cleanup_desc'), icon = 'broom', arrow = true, onSelect = Admin.cleanup },
            { title = T('admin_logs'), description = T('admin_logs_desc'), icon = 'scroll', arrow = true, onSelect = function() Admin.logs() end },
            { title = T('admin_creator'), description = T('admin_creator_desc'), icon = 'draw-polygon', onSelect = function()
                ExecuteCommand(Config.Commands.creator)
            end },
        },
    })
end

RegisterNetEvent('blaze_garages:client:admin', function() Admin.open() end)
RegisterNetEvent('blaze_garages:client:adminVehicle', function(id) Admin.vehicle(id) end)

-- Repair the car in the world too (sent to the client that owns the entity)
RegisterNetEvent('blaze_garages:client:adminRepair', function(netId)
    local veh = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
    if veh == 0 or not DoesEntityExist(veh) then return end
    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    SetVehicleEngineHealth(veh, 1000.0)
    SetVehicleBodyHealth(veh, 1000.0)
    SetVehicleDirtLevel(veh, 0.0)
end)
