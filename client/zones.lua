-- Garage zones, blips and the way in: '[E]' prompt and radial items while you stand in a zone.
-- Nothing runs every frame: ox_lib zones call onEnter / onExit, and the prompt only changes when you get in or out
-- of a vehicle.
-- Not called 'Zones': ox_lib's zone module sets a global with that name the first time a zone is made.
GarageZones = {}

local garages = {}   -- id -> garage
local zones = {}     -- id -> ox_lib zone
local blips = {}     -- id -> blip
local current        -- id of the garage we stand in (and may use)
local loaded = false

function GarageZones.get(id) return garages[id] end
function GarageZones.all() return garages end
function GarageZones.current() return current end

--- Can this player see / use the garage? (the server checks again on every action)
local function canSee(g)
    if not g or not g.enabled then return false end
    local pd = BG.pd()
    if g.type == 'job' then return pd.job and pd.job.name == g.job end
    if g.type == 'gang' then return pd.gang and pd.gang.name == g.gang end
    if g.type == 'property' then return lib.callback.await('blaze_garages:canUse', false, g.id) == true end
    return true
end
GarageZones.canSee = canSee

---------------------------------------------------------------------------------------------------
-- Prompt + radial
---------------------------------------------------------------------------------------------------
local function parking(vehicle)
    local g = garages[current]
    return vehicle and g and g.type ~= 'depot' and cache.seat == -1
end

local door -- id of the interior garage whose door we stand at

function GarageZones.door() return door end

local function refresh(vehicle)
    if vehicle == nil then vehicle = cache.vehicle end
    if Interior.active() then return end -- the interior draws its own prompts
    if door and not vehicle and garages[door] then
        -- at an interior garage's door, on foot: '[E] Enter garage' wins over the zone prompt
        lib.removeRadialItem('blaze_garages_open')
        lib.removeRadialItem('blaze_garages_park')
        UI.textUI(('[%s] %s'):format(Config.Interact.keybind, T('prompt_enter')), { icon = 'door-open' })
        if Config.Interact.radial then
            lib.addRadialItem({ id = 'blaze_garages_enter', icon = 'door-open', label = T('prompt_enter'),
                onSelect = function() if door then Interior.enter(door) end end })
        end
        return
    end
    lib.removeRadialItem('blaze_garages_enter')
    if not current then
        UI.textUI(false)
        if Config.Interact.radial then
            lib.removeRadialItem('blaze_garages_open')
            lib.removeRadialItem('blaze_garages_park')
        end
        return
    end
    local g = garages[current]
    local park = parking(vehicle)
    if Config.Interact.key then
        local text = park and T('prompt_park') or (g.type == 'depot' and T('prompt_depot') or T('prompt_open'))
        UI.textUI(('[%s] %s'):format(Config.Interact.keybind, text), { icon = park and 'square-parking' or 'warehouse' })
    else
        UI.textUI(false)
    end
    if Config.Interact.radial then
        if park then
            lib.removeRadialItem('blaze_garages_open')
            lib.addRadialItem({ id = 'blaze_garages_park', icon = 'square-parking', label = T('radial_park'),
                onSelect = function() if current then Park.park(current) end end })
        else
            lib.removeRadialItem('blaze_garages_park')
            lib.addRadialItem({ id = 'blaze_garages_open', icon = 'warehouse', label = g.type == 'depot' and T('radial_depot') or T('radial_open'),
                onSelect = function() if current then Menu.open(current) end end })
        end
    end
end
GarageZones.refresh = refresh

function GarageZones.setDoor(id)
    door = id
    refresh()
end

lib.onCache('vehicle', function(v) if current or door then SetTimeout(0, function() refresh(v or false) end) end end)
lib.onCache('seat', function() if current then SetTimeout(0, function() refresh() end) end end)

-- The E key (players can rebind it). Always registered: interiors use it even when Config.Interact.key is off.
lib.addKeybind({
    name = 'blaze_garages_use',
    description = T('keybind_desc'),
    defaultKey = Config.Interact.keybind,
    onPressed = function()
        if IsPauseMenuActive() or Menu.busy then return end
        if Interior.active() then return Interior.press() end
        if door and not cache.vehicle then return Interior.enter(door) end
        if not current or not Config.Interact.key then return end
        if parking(cache.vehicle) then Park.park(current) else Menu.open(current) end
    end,
})

---------------------------------------------------------------------------------------------------
-- GarageZones + blips
---------------------------------------------------------------------------------------------------
local function removeBlip(id)
    if blips[id] then RemoveBlip(blips[id]) blips[id] = nil end
end

local function makeBlip(g)
    removeBlip(g.id)
    if not g.enabled or not g.blip or not g.blip.enabled then return end
    if (g.type == 'job' or g.type == 'gang') and not canSee(g) then return end
    local c = BG.zoneCenter(g.zone)
    local b = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(b, g.blip.sprite or 357)
    SetBlipColour(b, g.blip.color or 3)
    SetBlipScale(b, g.blip.scale or 0.7)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(g.label)
    EndTextCommandSetBlipName(b)
    blips[g.id] = b
end

local function removeZone(id)
    if zones[id] then zones[id]:remove() zones[id] = nil end
    if current == id then current = nil refresh() end
end

local function makeZone(g)
    removeZone(g.id)
    if not g.enabled or not g.zone then return end
    local opts = {
        debug = Config.Debug,
        onEnter = function(self)
            CreateThread(function()
                if not canSee(g) then return end
                if not self:contains(GetEntityCoords(cache.ped)) then return end -- left while we asked the server
                current = g.id
                refresh()
            end)
        end,
        onExit = function()
            if current == g.id then current = nil refresh() end
        end,
    }
    if g.zone.kind == 'poly' then
        opts.points = g.zone.points
        opts.thickness = g.zone.thickness or Config.Creator.zoneHeight
        zones[g.id] = lib.zones.poly(opts)
    else
        opts.coords, opts.size, opts.rotation = g.zone.coords, g.zone.size, g.zone.rotation or 0.0
        zones[g.id] = lib.zones.box(opts)
    end
end

local function set(id, data)
    removeZone(id)
    removeBlip(id)
    Interior.removeDoor(id)
    GarageBarriers.remove(id)
    garages[id] = data and BG.deserialize(data) or nil
    if garages[id] then
        makeZone(garages[id])
        makeBlip(garages[id])
        Interior.setDoor(garages[id])
        GarageBarriers.set(garages[id])
    end
end

function GarageZones.load()
    local list = lib.callback.await('blaze_garages:getGarages', false) or {}
    for id in pairs(garages) do set(id, nil) end
    for id, data in pairs(list) do set(id, data) end
    loaded = true
    Interior.rescue()
end

function GarageZones.unload()
    for id in pairs(garages) do set(id, nil) end
    current = nil
    refresh()
    loaded = false
end

--- Blips of job / gang garages follow your job and gang
local function refreshBlips() for _, g in pairs(garages) do makeBlip(g) end end

RegisterNetEvent('blaze_garages:client:garage', function(id, data)
    if loaded then set(id, data) end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() GarageZones.load() end)
RegisterNetEvent('qbx_core:client:playerLoggedOut', function() GarageZones.unload() end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function() SetTimeout(500, refreshBlips) end)
RegisterNetEvent('QBCore:Client:OnGangUpdate', function() SetTimeout(500, refreshBlips) end)

AddEventHandler('onResourceStop', function(res)
    if res ~= BG.RES then return end
    UI.textUI(false)
    for id in pairs(blips) do removeBlip(id) end
end)

CreateThread(function()
    if LocalPlayer.state.isLoggedIn then GarageZones.load() end
end)
