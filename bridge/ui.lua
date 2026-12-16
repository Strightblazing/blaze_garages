--[[
    blaze_garages · bridge/ui.lua
    The ONE place that talks to ox_lib or lation_ui. Every other file calls UI.* instead.

      UI.notify(data)                    notification            (server: UI.notify(source, data))
      UI.context(menu)                   register + open a menu / context list
      UI.registerMenu(menu) / UI.menu(id) register a menu, open a registered menu by id
      UI.hideMenu()                      close the open menu
      UI.input(heading, rows, options)   input dialog (ox_lib row format)  -> array of values or nil
      UI.confirm(data)                   yes/no pop-up                     -> true / false
      UI.progress(data)                  progress bar / circle             -> true when finished, false if cancelled
      UI.cancelProgress() / UI.progressActive()
      UI.skillcheck(difficulty, inputs)  skill check                       -> true / false
      UI.textUI(text, options)           help prompt ('[E] Do this'); UI.textUI(false) hides it

    Config.Lation picks the library: 'auto' (Lation when lation_ui runs), true (always Lation), false (always ox_lib).
    Lation export names follow lationscripts.com/docs/modern-ui (same mapping as Blaze Medical and Blaze Fuel).
]]

UI = UI or {}

local RES = GetCurrentResourceName()

--- true when lation_ui should draw the UI right now
function UI.lation()
    if Config.Lation == false then return false end
    return GetResourceState('lation_ui') == 'started'
end

--- Text describing which UI is active, for the console
function UI.describe()
    local running = GetResourceState('lation_ui') == 'started'
    if Config.Lation == false then return 'ox_lib (Lation turned off in config)' end
    if Config.Lation == true then
        return running and 'Lation UI (forced on)' or 'ox_lib (Config.Lation = true but lation_ui is NOT running!)'
    end
    return running and 'Lation UI (auto-detected)' or 'ox_lib (lation_ui not running)'
end

---------------------------------------------------------------------------------------------------
-- SERVER: notifications are sent to the player's client; print the active UI on start
---------------------------------------------------------------------------------------------------
if IsDuplicityVersion() then
    --- Send a notification to one player (it is drawn by their client through UI.notify)
    ---@param source number player id
    ---@param data table { title?, description, type? = 'inform'|'success'|'error'|'warning', duration? }
    function UI.notify(source, data)
        TriggerClientEvent(RES .. ':notify', source, data)
    end

    CreateThread(function()
        Wait(1500) -- give lation_ui a moment in case it starts after us
        print(('^2[%s]^7 UI: %s'):format(RES, UI.describe()))
        if Config.Lation == true and GetResourceState('lation_ui') ~= 'started' then
            print(('^3[%s]^7 WARNING: Config.Lation is true but lation_ui is not started. Using ox_lib instead.'):format(RES))
        end
    end)
    return
end

---------------------------------------------------------------------------------------------------
-- CLIENT
---------------------------------------------------------------------------------------------------
local function L() return exports.lation_ui end

-- Run the Lation version; if it errors (e.g. lation_ui restarting), fall back to the ox_lib version
local function via(what, lationFn, oxFn, ...)
    if UI.lation() then
        local res = table.pack(pcall(lationFn, ...))
        if res[1] then return table.unpack(res, 2, res.n) end
        print(('^3[%s]^7 Lation UI %s failed (%s); using ox_lib.'):format(RES, what, tostring(res[2])))
    end
    return oxFn(...)
end

-- Notifications ---------------------------------------------------------------------------------
function UI.notify(data)
    if type(data) == 'string' then data = { description = data } end
    data.type = data.type or 'inform'
    data.position = data.position or Config.NotifyPosition
    return via('notify', function(d)
        L():notify({ title = d.title, message = d.description, description = d.description, type = d.type,
            duration = d.duration, icon = d.icon, iconColor = d.iconColor, id = d.id, position = d.position })
    end, function(d) lib.notify(d) end, data)
end

RegisterNetEvent(RES .. ':notify', function(data) UI.notify(data) end)

-- Menus / context lists (ox_lib context-menu format) ----------------------------------------------
-- Lation's menu takes the same option fields (title, description, icon, iconColor, progress, readOnly,
-- disabled, onSelect, arrow, menu, metadata) plus extras like subtitle and keybind tags.
local function dress(menu)
    local m = {}
    for k, v in pairs(menu) do m[k] = v end
    if m.subtitle == nil then m.subtitle = 'Blaze Garages' end
    if m.headerIcon == nil then m.headerIcon = 'fas fa-warehouse' end
    return m
end

function UI.registerMenu(menu)
    return via('registerMenu', function(m) L():registerMenu(dress(m)) end, function(m) lib.registerContext(m) end, menu)
end

function UI.menu(id)
    return via('showMenu', function(i) L():showMenu(i) end, function(i) lib.showContext(i) end, id)
end

function UI.context(menu)
    UI.registerMenu(menu)
    UI.menu(menu.id)
end

function UI.hideMenu()
    return via('hideMenu', function() L():hideMenu(false) end, function() lib.hideContext(false) end)
end

-- Input dialog ------------------------------------------------------------------------------------
function UI.input(heading, rows, options)
    return via('input', function(h, r, o)
        o = o or {}
        local fields = {}
        for i, row in ipairs(r or {}) do
            if type(row) == 'string' then row = { type = 'input', label = row } end
            local f = {}
            for k, v in pairs(row) do f[k] = v end
            if f.type == 'number' and f.precision and not f.step then f.step = 10 ^ -f.precision end
            f.precision = nil
            fields[i] = f
        end
        local values = L():input({ title = h, subtitle = o.subtitle, options = fields, cancel = o.allowCancel ~= false,
            submitText = o.submitText, cancelText = o.cancelText })
        if not values then return nil end
        for i, v in pairs(values) do if v == '' and fields[i] and fields[i].type ~= 'input' then values[i] = nil end end
        return values
    end, function(h, r, o) return lib.inputDialog(h, r, o) end, heading, rows, options)
end

-- Confirm pop-up ----------------------------------------------------------------------------------
---@param data table { header, content, icon?, confirm? = 'Yes', cancel? = 'No' }
---@return boolean
function UI.confirm(data)
    local alert = {
        header = data.header, content = data.content, centered = true, cancel = true,
        labels = { confirm = data.confirm or 'Yes', cancel = data.cancel or 'No' },
    }
    local result = via('alert', function(a)
        local copy = {}
        for k, v in pairs(a) do copy[k] = v end
        copy.icon = data.icon and ('fas fa-' .. data.icon:gsub('^fas fa%-', '')) or 'fas fa-warehouse'
        return L():alert(copy)
    end, function(a) return lib.alertDialog(a) end, alert)
    return result == 'confirm'
end

-- Progress ----------------------------------------------------------------------------------------
---@param data table ox_lib progress options (duration, label, canCancel, disable, anim, prop...)
---@return boolean finished
function UI.progress(data)
    return via('progressBar', function(d)
        local p = {}
        for k, v in pairs(d) do p[k] = v end
        p.canCancel = d.canCancel == true
        p.icon = p.icon or 'warehouse'
        return L():progressBar(p)
    end, function(d)
        if Config.ProgressStyle == 'bar' then return lib.progressBar(d) end
        return lib.progressCircle(d)
    end, data)
end

function UI.progressActive()
    return via('progressActive', function() return L():progressActive() end, function() return lib.progressActive() end)
end

function UI.cancelProgress()
    return via('cancelProgress', function() return L():cancelProgress() end, function() return lib.cancelProgress() end)
end

-- Skill check -------------------------------------------------------------------------------------
function UI.skillcheck(difficulty, inputs)
    return via('skillCheck', function(d, i) return L():skillCheck(nil, d, i) end,
        function(d, i) return lib.skillCheck(d, i) end, difficulty, inputs)
end

-- Text / help prompt ------------------------------------------------------------------------------
local textOpen = false
---@param text string|false '[E] Open garage', or false to hide
function UI.textUI(text, options)
    if not text then
        textOpen = false
        return via('hideText', function() L():hideText() end, function() lib.hideTextUI() end)
    end
    textOpen = true
    return via('showText', function(t, o)
        o = o or {}
        local key, rest = tostring(t):match('^%[(%w+)%]%s*(.+)$') -- '[E] Do this' -> keybind E + 'Do this'
        L():showText({ title = o.title, description = rest or t, keybind = key, icon = o.icon, iconColor = o.iconColor,
            position = o.position })
    end, function(t, o) lib.showTextUI(t, o) end, text, options)
end
