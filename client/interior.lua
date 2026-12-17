-- Interior garages (client): the door outside, the private interior with your cars in the bays, the info card when
-- you walk up to a car, and driving one out. Only runs a check loop (4 times a second) while you are inside.
Interior = {}

local doors = {}     -- garage id -> door zone
local active         -- { g, cars = {...}, page, shown = { [veh] = entry }, mode, key }

local CARD_KEY       -- what the text card shows right now (so it's only redrawn when it changes)

function Interior.active() return active ~= nil end

---------------------------------------------------------------------------------------------------
-- Door outside
---------------------------------------------------------------------------------------------------
function Interior.removeDoor(id)
    if doors[id] then doors[id]:remove() doors[id] = nil end
    if GarageZones.door() == id then GarageZones.setDoor(nil) end
end

function Interior.setDoor(g)
    Interior.removeDoor(g.id)
    local i = g.interior
    if not g.enabled or not i or not i.door or not i.entry or #(i.bays or {}) == 0 then return end
    doors[g.id] = lib.zones.sphere({
        coords = vec3(i.door.x, i.door.y, i.door.z), radius = Config.Interior.doorRadius, debug = Config.Debug,
        onEnter = function()
            CreateThread(function()
                if GarageZones.canSee(g) then GarageZones.setDoor(g.id) end
            end)
        end,
        onExit = function() if GarageZones.door() == g.id then GarageZones.setDoor(nil) end end,
    })
end

---------------------------------------------------------------------------------------------------
-- Info card
---------------------------------------------------------------------------------------------------
local function upgrades(p)
    local out = {}
    local function lvl(key, name) if (tonumber(p[key]) or -1) >= 0 then out[#out + 1] = ('%s %d'):format(name, p[key] + 1) end end
    lvl('modEngine', T('up_engine'))
    lvl('modBrakes', T('up_brakes'))
    lvl('modTransmission', T('up_transmission'))
    lvl('modSuspension', T('up_suspension'))
    if p.modTurbo then out[#out + 1] = T('up_turbo') end
    if (tonumber(p.modArmor) or -1) >= 0 then out[#out + 1] = T('up_armor', (p.modArmor + 1) * 20) end
    if (tonumber(p.modLivery) or -1) >= 0 or (tonumber(p.livery) or -1) > 0 then out[#out + 1] = T('up_livery') end
    if type(p.neonEnabled) == 'table' then
        for _, on in pairs(p.neonEnabled) do if on then out[#out + 1] = T('up_neon') break end end
    end
    if (tonumber(p.windowTint) or -1) > 0 then out[#out + 1] = T('up_tint') end
    return out
end

--- The info card: title, plate, then one row per stat with a coloured icon. drive: 'near' = walking up to it, true = sitting in it
local function card(e, drive)
    local plate = e.plate .. (e.plate ~= e.realPlate and (' · ' .. T('fake_plate_tag')) or '')
    local eng, engC = BG.conditionText(e.engine)
    local bod, bodC = BG.conditionText(e.body)
    local rows = {
        { icon = 'gas-pump', iconColor = UI.pctColor(e.fuel), label = ('%s: %d%%'):format(T('fuel'), e.fuel) },
        { icon = 'gear', iconColor = engC, label = ('%s: %d%% · %s'):format(T('engine'), e.engine, eng) },
        { icon = 'car-burst', iconColor = bodC, label = ('%s: %d%% · %s'):format(T('body'), e.body, bod) },
        { icon = 'soap', iconColor = BG.dirtColor(e.dirt or 0), label = ('%s: %s'):format(T('dirt'), BG.dirtText(e.dirt or 0)) },
    }
    if (e.tyres or 0) > 0 then
        rows[#rows + 1] = { icon = 'circle-exclamation', iconColor = UI.Color.red, label = ('%s: %s'):format(T('tyres'), T('tyres_burst', e.tyres)) }
    end
    local up = upgrades(e.props or {})
    if #up > 0 then rows[#rows + 1] = { icon = 'wrench', iconColor = UI.Color.purple, label = table.concat(up, ' · ') } end
    if drive == 'near' then
        rows[#rows + 1] = { icon = 'key', iconColor = UI.Color.gold, label = T('interior_get_in') }
        rows[#rows + 1] = { icon = 'road', iconColor = UI.Color.green, label = T('interior_drive_now'), keybind = Config.Interact.keybind }
    elseif drive then
        rows[#rows + 1] = { icon = 'location-arrow', iconColor = UI.Color.green, label = T('interior_to_exit') }
        rows[#rows + 1] = { icon = 'road', iconColor = UI.Color.green, label = T('interior_drive_now'), keybind = Config.Interact.keybind }
    end
    return { title = BG.carName(e), description = plate, icon = 'car', iconColor = BG.carColor(e), rows = rows }
end

--- Show a card (table) or a prompt (string) once; key stops it being redrawn 4 times a second
local function show(key, content, icon)
    if key and key == CARD_KEY then return end
    CARD_KEY = key
    if not content then UI.textUI(false)
    elseif type(content) == 'table' then UI.card(content)
    else UI.textUI(content, { icon = icon or 'car' }) end
end

---------------------------------------------------------------------------------------------------
-- Cars in the bays
---------------------------------------------------------------------------------------------------
local function clearCars()
    if not active then return end
    for veh in pairs(active.shown) do if DoesEntityExist(veh) then DeleteEntity(veh) end end
    active.shown = {}
end

local function placeCars()
    clearCars()
    local bays = active.g.interior.bays
    local first = (active.page - 1) * #bays
    for i, bay in ipairs(bays) do
        local e = active.cars[first + i]
        if not e then break end
        local hash = joaat(e.model)
        if IsModelInCdimage(hash) and pcall(lib.requestModel, hash, 8000) then
            local veh = CreateVehicle(hash, bay.x, bay.y, bay.z, bay.w, false, false)
            SetModelAsNoLongerNeeded(hash)
            SetVehicleOnGroundProperly(veh)
            lib.setVehicleProperties(veh, e.props or {})
            SetVehicleDoorsLocked(veh, 1)
            SetVehicleEngineOn(veh, false, true, true)
            SetVehicleUndriveable(veh, true) -- until you get in
            SetVehicleNeedsToBeHotwired(veh, false)  -- get straight in: no hotwire, no smashed window
            SetVehicleHasBeenOwnedByPlayer(veh, true)
            SetVehRadioStation(veh, 'OFF')
            active.shown[veh] = e
        end
    end
end

local function pages()
    return math.max(1, math.ceil(#active.cars / #active.g.interior.bays))
end

---------------------------------------------------------------------------------------------------
-- In / out
---------------------------------------------------------------------------------------------------
local function fadeOut() DoScreenFadeOut(400) while not IsScreenFadedOut() do Wait(0) end end
local function fadeIn() DoScreenFadeIn(500) end

local function loadAt(coords)
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    local interior = GetInteriorAtCoords(coords.x, coords.y, coords.z)
    if interior ~= 0 then
        PinInteriorInMemory(interior)
        local t = GetGameTimer() + 4000
        while not IsInteriorReady(interior) and GetGameTimer() < t do Wait(50) end
    end
    local t = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(cache.ped) and GetGameTimer() < t do Wait(50) end
end

local function teleport(c)
    SetEntityCoords(cache.ped, c.x, c.y, c.z, false, false, false, false)
    if c.w then SetEntityHeading(cache.ped, c.w) end
end

local loop -- forward

--- Go in (door or garage menu). focusId: a vehicle to stand next to (its bay page is shown)
function Interior.enter(id, focusId)
    local g = GarageZones.get(id)
    if active or not g or not g.interior or Menu.busy or cache.vehicle then return end
    Menu.busy = true
    local data = lib.callback.await('blaze_garages:enterInterior', false, id)
    if not data then Menu.busy = false return end
    fadeOut()
    UI.textUI(false)
    active = { g = g, cars = data.cars or {}, page = 1, shown = {}, failed = {}, back = data.back }
    local spot = g.interior.entry
    if focusId then
        local bays = #g.interior.bays
        for n, e in ipairs(active.cars) do
            if e.id == focusId then
                active.page = math.ceil(n / bays)
                -- stand beside the car, facing it
                local b = g.interior.bays[(n - 1) % bays + 1]
                local r = math.rad(b.w)
                spot = vec4(b.x + math.cos(r) * 2.6, b.y + math.sin(r) * 2.6, b.z, (b.w + 90.0) % 360)
                break
            end
        end
    end
    FreezeEntityPosition(cache.ped, true)
    teleport(spot)
    loadAt(spot)
    FreezeEntityPosition(cache.ped, false)
    placeCars()
    Menu.busy = false
    fadeIn()
    if #active.cars == 0 then BG.notify('interior_empty') end
    CARD_KEY = nil
    CreateThread(loop)
end

--- Back out through the door (on foot)
function Interior.leave()
    if not active then return end
    local door = lib.callback.await('blaze_garages:exitInterior', false) or active.back or active.g.interior.door
    fadeOut()
    clearCars()
    active = nil
    show(nil, nil)
    teleport(door)
    loadAt(door)
    fadeIn()
    GarageZones.refresh()
end

--- Drive the car you sit in out of the garage
local function driveOut(e)
    if Menu.busy then return false end
    Menu.busy = true
    fadeOut()
    show(nil, nil)
    if cache.vehicle then TaskLeaveVehicle(cache.ped, cache.vehicle, 16) else ClearPedTasksImmediately(cache.ped) end
    Wait(50)
    clearCars()
    local ok, stillInside = lib.callback.await('blaze_garages:driveOut', false, e.id)
    if stillInside then
        -- nothing happened: put the cars back
        placeCars()
        Menu.busy = false
        fadeIn()
        return false
    end
    active = nil
    if ok then BG.waitFor(function() if cache.vehicle then return true end end, 6000) end
    Menu.busy = false
    fadeIn()
    GarageZones.refresh()
    return true
end

--- The exit: leave, or show the next cars when there are more than bays
local function exitMenu()
    if pages() <= 1 then return Interior.leave() end
    local opts = { { title = T('interior_leave'), icon = 'door-open', onSelect = Interior.leave } }
    for p = 1, pages() do
        local from = (p - 1) * #active.g.interior.bays + 1
        local to = math.min(#active.cars, p * #active.g.interior.bays)
        opts[#opts + 1] = { title = T('interior_page', from, to), icon = 'car', disabled = p == active.page, onSelect = function()
            fadeOut()
            active.page = p
            placeCars()
            fadeIn()
        end }
    end
    UI.context({ id = 'blaze_garages_interior', title = active.g.label, options = opts })
end

--- E while inside
function Interior.press()
    if not active or Menu.busy then return end
    if active.mode == 'drive' then
        local e = active.shown[cache.vehicle]
        if e then driveOut(e) end
    elseif active.mode == 'near' and active.near then
        driveOut(active.near)
    elseif active.mode == 'exit' then
        exitMenu()
    end
end

--- Where a car drives out: the garage's vehicle exit, else the entry point
local function exitPoint()
    local i = active.g.interior
    return i.exit or i.entry
end

--- Make a bay car yours to drive: unlocked, no hotwire, engine on (key scripts lock 'parked' cars)
local function release(veh)
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleDoorsLockedForAllPlayers(veh, false)
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehicleUndriveable(veh, false)
end

--- Green marker at the exit while you sit in a bay car (drawn every frame only then)
local function drawExit()
    if active.drawing then return end
    active.drawing = true
    CreateThread(function()
        while active and active.seated and cache.vehicle == active.seated do
            local x = exitPoint()
            DrawMarker(1, x.x, x.y, x.z - 1.0, 0, 0, 0, 0, 0, 0, Config.Interior.exitRadius * 2, Config.Interior.exitRadius * 2, 1.0,
                46, 204, 113, 120, false, false, 2, false, nil, nil, false)
            DrawMarker(21, x.x, x.y, x.z + 0.6, 0, 0, 0, 0, 180.0, 0, 1.0, 1.0, 1.0, 46, 204, 113, 200, true, true, 2, false, nil, nil, false)
            Wait(0)
        end
        if active then active.drawing = false end
    end)
end

--- Drive out once; if it fails (no free spawn outside...) don't retry until you get out and back in
local function tryOut(e)
    if active.failed[e.id] or Menu.busy then return end
    if not driveOut(e) and active then active.failed[e.id] = true end
end

function loop()
    local range = Config.Interior.infoRange
    while active do
        local ped = cache.ped
        local pos = GetEntityCoords(ped)
        local entry = active.g.interior.entry
        local veh = cache.vehicle
        local e = veh and active.shown[veh]
        local fast = false
        if e and cache.seat == -1 then
            active.mode, active.trying = 'drive', nil
            if not Config.Interior.driveToExit then
                tryOut(e)
            else
                if active.seated ~= veh then
                    -- just got in: keys, engine on, show the way out
                    active.seated = veh
                    release(veh)
                    SetVehicleEngineOn(veh, true, true, false)
                    drawExit()
                end
                show('drive' .. e.id, card(e, true))
                local x = exitPoint()
                if #(GetEntityCoords(veh) - vec3(x.x, x.y, x.z)) < Config.Interior.exitRadius then tryOut(e) end
                fast = true
            end
        elseif #(pos - vec3(entry.x, entry.y, entry.z)) < 1.6 and not veh then
            active.mode, active.seated, active.trying = 'exit', nil, nil
            local text = pages() > 1 and T('interior_exit_more') or T('interior_exit')
            show('exit', ('[%s] %s'):format(Config.Interact.keybind, text), 'door-open')
        else
            active.mode, active.near, active.seated = nil, nil, nil
            if not veh then active.failed = {} end -- out of the car: it may try again
            local trying = not veh and GetVehiclePedIsTryingToEnter(ped) or 0
            local tryE = trying ~= 0 and active.shown[trying]
            if tryE then
                -- walking up to get in: keys for it once, keep the doors open
                if not active.trying or active.trying.veh ~= trying then
                    active.trying = { veh = trying, at = GetGameTimer() }
                    lib.callback('blaze_garages:interiorKeys', false, function() end, tryE.id)
                end
                release(trying)
                fast = true
                -- a key script still won't let you in: drive it out anyway
                if GetGameTimer() - active.trying.at > 3000 then tryOut(tryE) end
            else
                active.trying = nil
                local best, bestD
                if not veh then
                    for v, entry2 in pairs(active.shown) do
                        if DoesEntityExist(v) then
                            local d = #(pos - GetEntityCoords(v))
                            if d < range and (not bestD or d < bestD) then best, bestD = entry2, d end
                        end
                    end
                end
                if best then
                    active.mode, active.near = 'near', best
                    if Config.Interior.infoCard then show('card' .. best.id, card(best, 'near'))
                    else show('near' .. best.id, ('[%s] %s'):format(Config.Interact.keybind, T('interior_drive_now')), 'road') end
                else
                    show(nil, nil)
                end
            end
        end
        -- the player fell out of the world / got moved away: take them out
        if active and not Menu.busy and #(pos - vec3(entry.x, entry.y, entry.z)) > 250.0 then
            lib.callback.await('blaze_garages:exitInterior', false)
            clearCars()
            active = nil
            show(nil, nil)
        end
        Wait(fast and 50 or 250)
    end
    CARD_KEY = nil
end

---------------------------------------------------------------------------------------------------
-- Safety: resource restart / logged out inside
---------------------------------------------------------------------------------------------------
RegisterNetEvent('blaze_garages:client:leftInterior', function(door)
    if not active then return end
    clearCars()
    active = nil
    show(nil, nil)
    if door then teleport(door) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= BG.RES or not active then return end
    for veh in pairs(active.shown) do if DoesEntityExist(veh) then DeleteEntity(veh) end end
    local back = active.back or active.g.interior.door
    if back then teleport(back) end
end)

--- Logged in standing inside a garage interior (left the game inside): put them at that garage's door
function Interior.rescue()
    if active then return end
    local pos = GetEntityCoords(cache.ped)
    for _, g in pairs(GarageZones.all()) do
        local i = g.interior
        -- only underground interiors (the GTA Online garages sit below the map); office floors are real buildings
        local out = i and (i.door or (g.spawns and g.spawns[1]))
        if i and i.entry and out and i.entry.z < -30.0 and #(pos - vec3(i.entry.x, i.entry.y, i.entry.z)) < 60.0 then
            teleport(out)
            return
        end
    end
end
