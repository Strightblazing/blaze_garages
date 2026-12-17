-- /garagecreator: build and edit garages in game (admins). Everything is an ox_lib / Lation menu; zones are drawn
-- live: a box that follows you (arrow keys size it, Q/E turn it) or a poly you walk around (E drops a corner).
-- Nothing is saved until you press Save; the server checks the garage and syncs it to every player.
Creator = {}

local drawing = nil  -- the draft being drawn on screen
local tool = nil     -- 'box' | 'poly' while a zone tool runs

local TYPES = { { value = 'public', label = 'Public' }, { value = 'job', label = 'Job' }, { value = 'gang', label = 'Gang' }, { value = 'depot', label = 'Depot / impound' } }
local VTYPES = { { value = 'car', label = 'Cars & bikes' }, { value = 'air', label = 'Aircraft' }, { value = 'sea', label = 'Boats' } }

-- Controls
local C = { ENTER = 191, BACK = 194, E = 38, Q = 44, UP = 172, DOWN = 173, LEFT = 174, RIGHT = 175, PGUP = 10, PGDN = 11, SHIFT = 21 }

---------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------
local function line(a, b, r, g, bl) DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, r, g, bl, 255) end

local function boxCorners(zone)
    local c, s = zone.coords, zone.size
    local rad = math.rad(zone.rotation or 0.0)
    local cs, sn = math.cos(rad), math.sin(rad)
    local out = {}
    for i, p in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
        local lx, ly = p[1] * s.x / 2, p[2] * s.y / 2
        out[i] = vec2(c.x + lx * cs - ly * sn, c.y + lx * sn + ly * cs)
    end
    return out, c.z - s.z / 2, c.z + s.z / 2
end

--- Both faces of a triangle (DrawPoly only draws the side it faces)
local function tri(p1, p2, p3, r, g, b, a)
    DrawPoly(p1.x, p1.y, p1.z, p2.x, p2.y, p2.z, p3.x, p3.y, p3.z, r, g, b, a)
    DrawPoly(p3.x, p3.y, p3.z, p2.x, p2.y, p2.z, p1.x, p1.y, p1.z, r, g, b, a)
end

--- A zone in full colour: see-through walls and floor, solid edges. rgb defaults to orange (the one being edited)
local function drawZone(zone, extra, rgb)
    if not zone then return end
    local pts = {}
    if zone.kind == 'poly' then
        local half = (zone.thickness or Config.Creator.zoneHeight) / 2
        local all = {}
        for i, p in ipairs(zone.points) do all[i] = p end
        if extra then all[#all + 1] = extra end
        for i, p in ipairs(all) do pts[i] = { p = vec2(p.x, p.y), lo = p.z - half, hi = p.z + half } end
    else
        local corners, lo, hi = boxCorners(zone)
        for i, p in ipairs(corners) do pts[i] = { p = p, lo = lo, hi = hi } end
    end
    local n = #pts
    if n == 0 then return end
    local r, g, bl = 255, 140, 0
    if rgb then r, g, bl = rgb[1], rgb[2], rgb[3] end
    local wall = Config.Creator.wallAlpha or 70
    local floor = Config.Creator.floorAlpha or 45

    -- floor: a fan from the middle (exact for boxes and normal shapes)
    if n >= 3 then
        local cx, cy, cz = 0.0, 0.0, 0.0
        for _, p in ipairs(pts) do cx, cy, cz = cx + p.p.x, cy + p.p.y, cz + p.lo end
        local mid = vec3(cx / n, cy / n, cz / n + 0.05)
        for i = 1, n do
            local a, b = pts[i], pts[i % n + 1]
            tri(mid, vec3(a.p.x, a.p.y, a.lo + 0.05), vec3(b.p.x, b.p.y, b.lo + 0.05), r, g, bl, floor)
        end
    end

    for i = 1, n do
        local a, b = pts[i], pts[i % n + 1]
        local al, ah = vec3(a.p.x, a.p.y, a.lo), vec3(a.p.x, a.p.y, a.hi)
        local bl_, bh = vec3(b.p.x, b.p.y, b.lo), vec3(b.p.x, b.p.y, b.hi)
        if n > 1 then
            -- wall
            tri(al, bl_, bh, r, g, bl, wall)
            tri(al, bh, ah, r, g, bl, wall)
            -- edges
            line(al, bl_, r, g, bl)
            line(ah, bh, r, g, bl)
        end
        line(al, ah, 255, 255, 255) -- corner posts in white so corners stand out
    end
end

local function drawSpawns(spawns)
    for i, s in ipairs(spawns or {}) do
        DrawMarker(36, s.x, s.y, s.z + 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, s.w + 180.0, 1.5, 1.5, 1.5, 60, 200, 255, 180, false, false, 2, false, nil, nil, false)
        local r = math.rad(s.w)
        line(vec3(s.x, s.y, s.z + 0.1), vec3(s.x - math.sin(r) * 3.0, s.y + math.cos(r) * 3.0, s.z + 0.1), 60, 200, 255)
        if i == 1 then DrawMarker(2, s.x, s.y, s.z + 1.8, 0, 0, 0, 0, 180.0, 0, 0.4, 0.4, 0.4, 60, 200, 255, 200, true, true, 2, false, nil, nil, false) end
    end
end

local function drawInterior(i)
    if not i then return end
    if i.door then
        DrawMarker(1, i.door.x, i.door.y, i.door.z - 1.0, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 0.6, 255, 200, 0, 150, false, false, 2, false, nil, nil, false)
    end
    if i.exit then
        DrawMarker(1, i.exit.x, i.exit.y, i.exit.z - 1.0, 0, 0, 0, 0, 0, 0, (Config.Interior.exitRadius or 3.0) * 2, (Config.Interior.exitRadius or 3.0) * 2, 0.6, 59, 130, 246, 120, false, false, 2, false, nil, nil, false)
    end
    if i.entry then
        DrawMarker(1, i.entry.x, i.entry.y, i.entry.z - 1.0, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 0.6, 46, 204, 113, 150, false, false, 2, false, nil, nil, false)
    end
    for _, b in ipairs(i.bays or {}) do
        DrawMarker(36, b.x, b.y, b.z + 0.6, 0.0, 0.0, 0.0, 0.0, 0.0, b.w + 180.0, 1.2, 1.2, 1.2, 46, 204, 113, 180, false, false, 2, false, nil, nil, false)
        local r = math.rad(b.w)
        line(vec3(b.x, b.y, b.z), vec3(b.x - math.sin(r) * 2.5, b.y + math.cos(r) * 2.5, b.z), 46, 204, 113)
    end
end

local function startDrawing(draft)
    if drawing then drawing = draft return end
    drawing = draft
    CreateThread(function()
        while drawing do
            if not tool then
                drawZone(drawing.zone)
                drawSpawns(drawing.spawns)
                drawInterior(drawing.interior)
                -- stop drawing once far from the zone AND from the interior (you may be inside it, far below)
                local me = GetEntityCoords(cache.ped)
                local c = drawing.zone and BG.zoneCenter(drawing.zone)
                local e = drawing.interior and drawing.interior.entry
                if c and #(me - c) > 400.0 and (not e or #(me - vec3(e.x, e.y, e.z)) > 400.0) then drawing = nil end
            end
            Wait(0)
        end
    end)
end

local previewFor -- garage id (or true for a new one) whose barriers the creator is previewing

local function stopDrawing()
    drawing = nil
    if previewFor then
        GarageBarriers.endPreview(type(previewFor) == 'string' and previewFor or nil)
        previewFor = nil
    end
end

--- Show the draft's barriers (not the saved ones) while it's being edited
local function previewBarriers(draft, oldId)
    previewFor = oldId or true
    GarageBarriers.preview(oldId, draft.barriers)
end

---------------------------------------------------------------------------------------------------
-- Show all zones: every garage near you, outlined in its type's colour, with a name tag, spawns and door
---------------------------------------------------------------------------------------------------
local showAll = false

local function rgbOf(hex)
    hex = tostring(hex or '#ffffff'):gsub('#', '')
    return { tonumber(hex:sub(1, 2), 16) or 255, tonumber(hex:sub(3, 4), 16) or 255, tonumber(hex:sub(5, 6), 16) or 255 }
end

local TYPE_RGB = {
    public = rgbOf(UI.Color.blue), job = rgbOf(UI.Color.police), gang = rgbOf(UI.Color.purple),
    depot = rgbOf(UI.Color.orange), property = rgbOf(UI.Color.teal),
}

local function text3d(x, y, z, text, rgb)
    SetDrawOrigin(x, y, z, 0)
    SetTextScale(0.0, 0.35)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(rgb[1], rgb[2], rgb[3], 255)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function startShowAll()
    if showAll then return end
    showAll = true
    CreateThread(function()
        local near = {}
        local nextScan = 0
        while showAll do
            local me = GetEntityCoords(cache.ped)
            if GetGameTimer() >= nextScan then -- who is close enough to draw: checked once a second, not every frame
                nextScan = GetGameTimer() + 1000
                near = {}
                for _, g in pairs(GarageZones.all()) do
                    if g.zone and #(me - BG.zoneCenter(g.zone)) < 200.0 then near[#near + 1] = g end
                end
            end
            for _, g in ipairs(near) do
                -- the garage being edited is drawn by the editor already
                if not (drawing and drawing.id == g.id) then
                    local rgb = g.enabled and (TYPE_RGB[g.type] or TYPE_RGB.public) or { 148, 163, 184 }
                    drawZone(g.zone, nil, rgb)
                    drawSpawns(g.spawns)
                    local c = BG.zoneCenter(g.zone)
                    text3d(c.x, c.y, c.z + 1.0, ('%s~n~%s · %s%s'):format(g.label, g.id, g.type, g.enabled and '' or (' · ' .. T('off'))), rgb)
                    local d = g.interior and g.interior.door
                    if d then
                        DrawMarker(1, d.x, d.y, d.z - 1.0, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 0.6, 255, 200, 0, 150, false, false, 2, false, nil, nil, false)
                    end
                end
            end
            Wait(0)
        end
    end)
end

local function stopShowAll() showAll = false end

---------------------------------------------------------------------------------------------------
-- Zone tools
---------------------------------------------------------------------------------------------------
local function disableControls()
    for _, c in pairs(C) do DisableControlAction(0, c, true) end
    DisableControlAction(0, 200, true) -- pause menu
end

local function groundZ()
    local p = GetEntityCoords(cache.ped)
    return vec3(p.x, p.y, p.z - 0.95)
end

--- Box that follows you. Returns the zone or nil (cancelled).
local function boxTool(draft)
    local def = Config.Creator.boxSize[draft.vehicleType] or 12.0
    local old = draft.zone and draft.zone.kind == 'box' and draft.zone
    local size = old and vec3(old.size.x, old.size.y, old.size.z) or vec3(def, def, Config.Creator.zoneHeight)
    local rot = old and old.rotation or GetEntityHeading(cache.ped)
    tool = 'box'
    Menu.busy = true
    UI.textUI(T('box_help'))
    local result
    while true do
        disableControls()
        local fast = IsDisabledControlPressed(0, C.SHIFT) and 4 or 1
        local step = 0.05 * fast
        if IsDisabledControlPressed(0, C.UP) then size = vec3(size.x, size.y + step, size.z) end
        if IsDisabledControlPressed(0, C.DOWN) then size = vec3(size.x, math.max(1.0, size.y - step), size.z) end
        if IsDisabledControlPressed(0, C.RIGHT) then size = vec3(size.x + step, size.y, size.z) end
        if IsDisabledControlPressed(0, C.LEFT) then size = vec3(math.max(1.0, size.x - step), size.y, size.z) end
        if IsDisabledControlPressed(0, C.PGUP) then size = vec3(size.x, size.y, size.z + step) end
        if IsDisabledControlPressed(0, C.PGDN) then size = vec3(size.x, size.y, math.max(1.0, size.z - step)) end
        if IsDisabledControlPressed(0, C.Q) then rot = (rot + 0.5 * fast) % 360 end
        if IsDisabledControlPressed(0, C.E) then rot = (rot - 0.5 * fast) % 360 end
        local g = groundZ()
        local zone = { kind = 'box', coords = vec3(g.x, g.y, g.z + size.z / 2 - 1.0), size = size, rotation = rot }
        drawZone(zone)
        drawSpawns(draft.spawns)
        if IsDisabledControlJustPressed(0, C.ENTER) then result = zone break end
        if IsDisabledControlJustPressed(0, C.BACK) then break end
        Wait(0)
    end
    UI.textUI(false)
    tool = nil
    Menu.busy = false
    if result then
        result.coords = vec3(BG.round(result.coords.x), BG.round(result.coords.y), BG.round(result.coords.z))
        result.size = vec3(BG.round(result.size.x), BG.round(result.size.y), BG.round(result.size.z))
        result.rotation = BG.round(result.rotation)
    end
    return result
end

--- Place a barrier / gate: a see-through copy sits in front of you. Returns { model, coords = vec4 } or nil.
local function barrierTool(model, start)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not pcall(lib.requestModel, hash, 5000) then BG.notify('model_missing', 'error') return nil end
    local ped = cache.ped
    local obj = CreateObjectNoOffset(hash, 0.0, 0.0, 0.0, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetEntityAlpha(obj, 170, false)
    SetEntityCollision(obj, false, false)
    FreezeEntityPosition(obj, true)
    local dist, side, lift = 4.0, 0.0, 0.0
    local heading = start and start.w or GetEntityHeading(ped)
    if start then
        -- start where it already is
        local p = GetEntityCoords(ped)
        local r = math.rad(GetEntityHeading(ped))
        local dx, dy = start.x - p.x, start.y - p.y
        dist = dx * -math.sin(r) + dy * math.cos(r)
        side = dx * math.cos(r) + dy * math.sin(r)
    end
    tool = 'barrier'
    Menu.busy = true
    UI.textUI(T('barrier_help'))
    local result
    while true do
        disableControls()
        local fast = IsDisabledControlPressed(0, C.SHIFT) and 4 or 1
        local step = 0.03 * fast
        if IsDisabledControlPressed(0, C.UP) then dist = dist + step end
        if IsDisabledControlPressed(0, C.DOWN) then dist = dist - step end
        if IsDisabledControlPressed(0, C.RIGHT) then side = side + step end
        if IsDisabledControlPressed(0, C.LEFT) then side = side - step end
        if IsDisabledControlPressed(0, C.PGUP) then lift = lift + step / 2 end
        if IsDisabledControlPressed(0, C.PGDN) then lift = lift - step / 2 end
        if IsDisabledControlPressed(0, C.Q) then heading = (heading + 0.6 * fast) % 360 end
        if IsDisabledControlPressed(0, C.E) then heading = (heading - 0.6 * fast) % 360 end
        local p = GetEntityCoords(ped)
        local r = math.rad(GetEntityHeading(ped))
        local x = p.x - math.sin(r) * dist + math.cos(r) * side
        local y = p.y + math.cos(r) * dist + math.sin(r) * side
        local found, gz = GetGroundZFor_3dCoord(x, y, p.z + 2.0, false)
        local z = (found and gz or p.z - 1.0) + lift
        SetEntityCoordsNoOffset(obj, x, y, z, false, false, false)
        SetEntityHeading(obj, heading)
        if IsDisabledControlJustPressed(0, C.ENTER) then
            result = { model = model, coords = vec4(BG.round(x), BG.round(y), BG.round(z), BG.round(heading)) }
            break
        end
        if IsDisabledControlJustPressed(0, C.BACK) then break end
        Wait(0)
    end
    DeleteEntity(obj)
    UI.textUI(false)
    tool = nil
    Menu.busy = false
    return result
end

local function barriersMenu(draft, oldId)
    draft.barriers = draft.barriers or {}
    previewBarriers(draft, oldId)
    local reopen = function() barriersMenu(draft, oldId) end
    local function pickModel(kind)
        local list = Config.Barriers and Config.Barriers[kind] or {}
        local opts = {}
        for _, m in ipairs(list) do
            opts[#opts + 1] = { title = m, icon = kind == 'gates' and 'torii-gate' or 'road-barrier', onSelect = function()
                local b = barrierTool(m)
                if b then draft.barriers[#draft.barriers + 1] = b end
                reopen()
            end }
        end
        UI.context({ id = 'blaze_garages_c_bmodel', title = kind == 'gates' and T('c_gate_add') or T('c_barrier_add'), menu = 'blaze_garages_c_barriers', options = opts })
    end
    local opts = {
        { title = T('c_barrier_add'), description = T('c_barrier_add_desc'), icon = 'road-barrier', iconColor = UI.Color.green, arrow = true,
            disabled = #draft.barriers >= 20, onSelect = function() pickModel('barriers') end },
        { title = T('c_gate_add'), description = T('c_barrier_add_desc'), icon = 'torii-gate', iconColor = UI.Color.green, arrow = true,
            disabled = #draft.barriers >= 20, onSelect = function() pickModel('gates') end },
    }
    for n, b in ipairs(draft.barriers) do
        opts[#opts + 1] = { title = ('%d · %s'):format(n, b.model), description = ('%.1f, %.1f, %.1f · %.0f°'):format(b.coords.x, b.coords.y, b.coords.z, b.coords.w or 0),
            icon = 'road-barrier', arrow = true, onSelect = function()
                UI.context({ id = 'blaze_garages_c_barrier', title = b.model, menu = 'blaze_garages_c_barriers', options = {
                    { title = T('c_bay_move'), icon = 'location-crosshairs', onSelect = function()
                        local nb = barrierTool(b.model, b.coords)
                        if nb then draft.barriers[n] = nb end
                        reopen()
                    end },
                    { title = T('c_teleport'), icon = 'person-walking-arrow-right', onSelect = function()
                        SetEntityCoords(cache.ped, b.coords.x, b.coords.y - 3.0, b.coords.z, false, false, false, false)
                        reopen()
                    end },
                    { title = T('c_delete'), icon = 'trash', onSelect = function() table.remove(draft.barriers, n) reopen() end },
                } })
            end }
    end
    UI.context({ id = 'blaze_garages_c_barriers', title = T('c_barriers'), menu = 'blaze_garages_c_edit', options = opts,
        onExit = function() edit(draft, oldId) end })
end

--- Walk around the area, E drops a corner. Returns the zone or nil.
local function polyTool(draft)
    local points = {}
    local thickness = (draft.zone and draft.zone.thickness) or Config.Creator.zoneHeight
    tool = 'poly'
    Menu.busy = true
    UI.textUI(T('poly_help'))
    local result
    while true do
        disableControls()
        local here = groundZ()
        if IsDisabledControlJustPressed(0, C.E) then points[#points + 1] = vec3(BG.round(here.x), BG.round(here.y), BG.round(here.z + thickness / 2 - 1.0)) end
        if IsDisabledControlPressed(0, C.PGUP) then thickness = thickness + 0.05 end
        if IsDisabledControlPressed(0, C.PGDN) then thickness = math.max(1.0, thickness - 0.05) end
        if IsDisabledControlJustPressed(0, C.BACK) then
            if #points == 0 then break end
            points[#points] = nil
        end
        if IsDisabledControlJustPressed(0, C.ENTER) then
            if #points >= 3 then result = { kind = 'poly', points = points, thickness = BG.round(thickness) } break end
            BG.notify('poly_need3', 'error')
        end
        drawZone({ kind = 'poly', points = points, thickness = thickness }, vec3(here.x, here.y, here.z + thickness / 2 - 1.0))
        drawSpawns(draft.spawns)
        Wait(0)
    end
    UI.textUI(false)
    tool = nil
    Menu.busy = false
    return result
end

---------------------------------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------------------------------
local function groupOptions(kind)
    local ok, list = pcall(function() return kind == 'job' and exports.qbx_core:GetJobs() or exports.qbx_core:GetGangs() end)
    local out = {}
    for name, data in pairs(ok and list or {}) do out[#out + 1] = { value = name, label = ('%s (%s)'):format(data.label or name, name) } end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

local function copy(t)
    if type(t) ~= 'table' then return t end
    if type(t) == 'vector3' or type(t) == 'vector4' then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end

local edit -- forward

local function detailsInput(draft, oldId)
    local jobs, gangs = groupOptions('job'), groupOptions('gang')
    local rows = {
        { type = 'input', label = T('c_label'), default = draft.label, required = true, max = 60 },
        { type = 'input', label = T('c_id'), description = T('c_id_desc'), default = draft.id, max = 48 },
        { type = 'select', label = T('c_type'), options = TYPES, default = draft.type, required = true },
        { type = 'select', label = T('c_vtype'), options = VTYPES, default = draft.vehicleType, required = true },
        #jobs > 0 and { type = 'select', label = T('c_job'), options = jobs, default = draft.job, clearable = true, searchable = true }
            or { type = 'input', label = T('c_job'), default = draft.job },
        #gangs > 0 and { type = 'select', label = T('c_gang'), options = gangs, default = draft.gang, clearable = true, searchable = true }
            or { type = 'input', label = T('c_gang'), default = draft.gang },
        { type = 'number', label = T('c_grade'), default = draft.minGrade or 0, min = 0 },
        { type = 'checkbox', label = T('c_duty'), checked = draft.requireDuty },
        { type = 'checkbox', label = T('c_shared'), checked = draft.shared },
        { type = 'checkbox', label = T('c_enabled'), checked = draft.enabled ~= false },
    }
    local r = UI.input(T('c_details'), rows)
    if r then
        draft.label = r[1]
        draft.id = (r[2] and r[2] ~= '') and BG.slug(r[2]) or BG.slug(r[1])
        draft.type, draft.vehicleType = r[3], r[4]
        draft.job = draft.type == 'job' and r[5] ~= '' and r[5] or nil
        draft.gang = draft.type == 'gang' and r[6] ~= '' and r[6] or nil
        draft.minGrade = tonumber(r[7]) or 0
        draft.requireDuty, draft.shared, draft.enabled = r[8] == true, r[9] == true, r[10] == true
        if not draft.blip then
            local b = Config.Creator.blip[draft.type == 'depot' and 'depot' or draft.vehicleType]
            draft.blip = { enabled = draft.type == 'public' or draft.type == 'depot', sprite = b.sprite, color = b.color, scale = b.scale }
        end
    end
    edit(draft, oldId)
end

local function blipInput(draft, oldId)
    local b = draft.blip or {}
    local r = UI.input(T('c_blip'), {
        { type = 'checkbox', label = T('c_blip_on'), checked = b.enabled ~= false },
        { type = 'number', label = T('c_blip_sprite'), description = 'docs.fivem.net/docs/game-references/blips', default = b.sprite or 357, min = 1 },
        { type = 'number', label = T('c_blip_color'), default = b.color or 3, min = 0 },
        { type = 'number', label = T('c_blip_scale'), default = b.scale or 0.7, min = 0.1, max = 2.0, precision = 2 },
    })
    if r then draft.blip = { enabled = r[1] == true, sprite = tonumber(r[2]), color = tonumber(r[3]), scale = tonumber(r[4]) } end
    edit(draft, oldId)
end

local function spawnsMenu(draft, oldId)
    local opts = {
        { title = T('c_spawn_add'), description = T('c_spawn_add_desc'), icon = 'plus', onSelect = function()
            local e = cache.vehicle or cache.ped
            local p = GetEntityCoords(e)
            local z = cache.vehicle and p.z or p.z - 0.95
            draft.spawns[#draft.spawns + 1] = vec4(BG.round(p.x), BG.round(p.y), BG.round(z), BG.round(GetEntityHeading(e)))
            spawnsMenu(draft, oldId)
        end },
    }
    for i, s in ipairs(draft.spawns) do
        opts[#opts + 1] = {
            title = T('c_spawn_n', i), description = ('%.1f, %.1f, %.1f · %.0f°'):format(s.x, s.y, s.z, s.w), icon = 'location-dot', arrow = true,
            onSelect = function()
                UI.context({ id = 'blaze_garages_c_spawn', title = T('c_spawn_n', i), menu = 'blaze_garages_c_spawns', options = {
                    { title = T('c_teleport'), icon = 'person-walking-arrow-right', onSelect = function()
                        SetEntityCoords(cache.ped, s.x, s.y, s.z + 0.5, false, false, false, false)
                        SetEntityHeading(cache.ped, s.w)
                        spawnsMenu(draft, oldId)
                    end },
                    { title = T('c_spawn_first'), icon = 'arrow-up', disabled = i == 1, onSelect = function()
                        table.remove(draft.spawns, i)
                        table.insert(draft.spawns, 1, s)
                        spawnsMenu(draft, oldId)
                    end },
                    { title = T('c_delete'), icon = 'trash', onSelect = function()
                        table.remove(draft.spawns, i)
                        spawnsMenu(draft, oldId)
                    end },
                } })
            end,
        }
    end
    UI.context({ id = 'blaze_garages_c_spawns', title = T('c_spawns'), menu = 'blaze_garages_c_edit', options = opts,
        onExit = function() edit(draft, oldId) end })
end

--- The job's ranks by name, for the fleet rank pickers (nil if the job isn't known)
local function rankOptions(job, withNone)
    local grades = job and lib.callback.await('blaze_garages:jobGrades', false, job)
    if not grades or #grades == 0 then return nil end
    local opts = {}
    if withNone then opts[1] = { value = 'none', label = T('c_rank_none') } end
    for _, gr in ipairs(grades) do opts[#opts + 1] = { value = tostring(gr.value), label = ('%d · %s'):format(gr.value, gr.name) } end
    return opts, grades
end

local function rankText(grades, f)
    local function name(l)
        for _, gr in ipairs(grades or {}) do if gr.value == l then return gr.name end end
        return tostring(l)
    end
    local lo = name(f.minGrade or 0)
    if not f.maxGrade then return T('rank_and_up', lo) end
    if f.maxGrade == (f.minGrade or 0) then return lo end
    return ('%s - %s'):format(lo, name(f.maxGrade))
end

local function fleetInput(draft, oldId, index)
    local f = index and draft.fleet[index] or {}
    local lowOpts = rankOptions(draft.job, false)
    local highOpts = rankOptions(draft.job, true)
    local extras = {}
    for _, id in ipairs(f.extras or {}) do extras[#extras + 1] = tostring(id) end
    local r = UI.input(index and T('c_fleet_edit') or T('c_fleet_add'), {
        { type = 'input', label = T('c_model'), default = f.model, required = true },
        { type = 'input', label = T('c_fleet_label'), default = f.label },
        lowOpts and { type = 'select', label = T('c_rank_low'), options = lowOpts, default = tostring(f.minGrade or 0), required = true }
            or { type = 'number', label = T('c_rank_low'), default = f.minGrade or 0, min = 0 },
        highOpts and { type = 'select', label = T('c_rank_high'), description = T('c_rank_high_desc'), options = highOpts, default = f.maxGrade and tostring(f.maxGrade) or 'none' }
            or { type = 'number', label = T('c_rank_high'), description = T('c_rank_high_desc'), default = f.maxGrade, min = 0 },
        { type = 'input', label = T('c_plate'), description = T('c_plate_desc'), default = f.plate, max = 4 },
        { type = 'number', label = T('c_livery'), default = f.livery, min = 0 },
        { type = 'input', label = T('c_extras'), description = T('c_extras_desc'), default = table.concat(extras, ',') },
        { type = 'number', label = T('c_color1'), default = f.color1, min = 0, max = 160 },
        { type = 'number', label = T('c_color2'), default = f.color2, min = 0, max = 160 },
        { type = 'number', label = T('fuel'), default = f.fuel or 100, min = 0, max = 100 },
        { type = 'checkbox', label = T('c_fleet_customize'), description = T('c_fleet_customize_desc'), checked = f.customize == true },
    })
    if r then
        local model = tostring(r[1]):lower():gsub('%s', '')
        if not IsModelInCdimage(joaat(model)) or not IsModelAVehicle(joaat(model)) then
            BG.notify('model_missing', 'error')
        else
            local ex = {}
            for id in tostring(r[7] or ''):gmatch('%d+') do ex[#ex + 1] = tonumber(id) end
            local lo = tonumber(r[3]) or 0
            local hi = tonumber(r[4]) -- 'none' -> nil
            if hi and hi < lo then lo, hi = hi, lo end
            local entry = {
                model = model, label = (r[2] and r[2] ~= '') and r[2] or BG.vehicleLabel(model), minGrade = lo, maxGrade = hi,
                plate = (r[5] and r[5] ~= '') and r[5]:upper() or nil, livery = tonumber(r[6]), extras = #ex > 0 and ex or nil,
                color1 = tonumber(r[8]), color2 = tonumber(r[9]), fuel = tonumber(r[10]) or 100, customize = r[11] == true or nil,
            }
            if index then draft.fleet[index] = entry else draft.fleet[#draft.fleet + 1] = entry end
        end
    end
    Creator.fleetMenu(draft, oldId)
end

function Creator.fleetMenu(draft, oldId)
    local _, grades = rankOptions(draft.job, false)
    local opts = { { title = T('c_fleet_add'), icon = 'plus', onSelect = function() fleetInput(draft, oldId) end } }
    for i, f in ipairs(draft.fleet) do
        opts[#opts + 1] = {
            title = f.label or f.model, description = ('%s · %s%s'):format(f.model, rankText(grades, f), f.plate and (' · ' .. f.plate) or ''),
            icon = 'car-side', arrow = true, onSelect = function()
                UI.context({ id = 'blaze_garages_c_fleet1', title = f.label or f.model, menu = 'blaze_garages_c_fleet', options = {
                    { title = T('c_fleet_edit'), icon = 'pen', onSelect = function() fleetInput(draft, oldId, i) end },
                    { title = T('c_up'), icon = 'arrow-up', disabled = i == 1, onSelect = function()
                        draft.fleet[i], draft.fleet[i - 1] = draft.fleet[i - 1], draft.fleet[i]
                        Creator.fleetMenu(draft, oldId)
                    end },
                    { title = T('c_delete'), icon = 'trash', onSelect = function() table.remove(draft.fleet, i) Creator.fleetMenu(draft, oldId) end },
                } })
            end,
        }
    end
    UI.context({ id = 'blaze_garages_c_fleet', title = T('c_fleet'), menu = 'blaze_garages_c_edit', options = opts,
        onExit = function() edit(draft, oldId) end })
end

---------------------------------------------------------------------------------------------------
-- Interior
---------------------------------------------------------------------------------------------------
local function here(lift)
    local e = cache.vehicle or cache.ped
    local p = GetEntityCoords(e)
    local z = cache.vehicle and p.z or (p.z - (lift or 0.0))
    return vec4(BG.round(p.x), BG.round(p.y), BG.round(z), BG.round(GetEntityHeading(e)))
end

local function tp(c)
    SetEntityCoords(cache.ped, c.x, c.y, c.z, false, false, false, false)
    if c.w then SetEntityHeading(cache.ped, c.w) end
end

local function baysMenu(draft, oldId)
    local i = draft.interior
    local opts = {
        { title = T('c_bay_add'), description = T('c_bay_add_desc'), icon = 'plus', onSelect = function()
            i.bays[#i.bays + 1] = here(0.6) -- bays sit a little above the floor, like GTA's own
            baysMenu(draft, oldId)
        end },
    }
    for n, b in ipairs(i.bays) do
        opts[#opts + 1] = {
            title = T('c_bay_n', n), description = ('%.1f, %.1f, %.1f · %.0f°'):format(b.x, b.y, b.z, b.w), icon = 'square-parking', arrow = true,
            onSelect = function()
                UI.context({ id = 'blaze_garages_c_bay', title = T('c_bay_n', n), menu = 'blaze_garages_c_bays', options = {
                    { title = T('c_teleport'), icon = 'person-walking-arrow-right', onSelect = function() tp(b) baysMenu(draft, oldId) end },
                    { title = T('c_bay_move'), icon = 'location-crosshairs', onSelect = function() i.bays[n] = here(0.6) baysMenu(draft, oldId) end },
                    { title = T('c_delete'), icon = 'trash', onSelect = function() table.remove(i.bays, n) baysMenu(draft, oldId) end },
                } })
            end,
        }
    end
    UI.context({ id = 'blaze_garages_c_bays', title = T('c_bays'), menu = 'blaze_garages_c_interior', options = opts,
        onExit = function() Creator.interiorMenu(draft, oldId) end })
end

local function presetMenu(draft, oldId)
    local opts = {
        { title = T('c_interior_none'), icon = 'ban', onSelect = function() draft.interior = nil Creator.interiorMenu(draft, oldId) end },
    }
    for _, key in ipairs(BG.InteriorOrder) do
        local p = BG.Interiors[key]
        opts[#opts + 1] = {
            title = p.label, description = T('c_interior_bays', #p.bays) .. ((p.vehicleType ~= draft.vehicleType) and (' · ' .. T('c_interior_type', p.vehicleType)) or ''),
            icon = 'warehouse', onSelect = function()
                local old = draft.interior or {}
                local bays = {}
                for n, b in ipairs(p.bays) do bays[n] = b end
                draft.interior = { preset = key, door = old.door, entry = p.entry or old.entry, exit = p.exit or old.exit, bays = bays }
                Creator.interiorMenu(draft, oldId)
            end,
        }
    end
    UI.context({ id = 'blaze_garages_c_preset', title = T('c_interior_pick'), menu = 'blaze_garages_c_interior', options = opts })
end

function Creator.interiorMenu(draft, oldId)
    local i = draft.interior
    local preset = i and BG.Interiors[i.preset]
    local opts = {
        { title = T('c_interior_preset'), description = preset and preset.label or T('c_interior_none'), icon = 'warehouse', arrow = true,
            onSelect = function() presetMenu(draft, oldId) end },
    }
    if i then
        opts[#opts + 1] = { title = T('c_door_set'), description = i.door and T('c_set') or T('c_door_desc'), icon = 'door-open',
            iconColor = i.door and '#2ecc71' or '#94a3b8', onSelect = function()
                if cache.vehicle then BG.notify('get_out_first', 'error') return Creator.interiorMenu(draft, oldId) end
                i.door = here(0.0)
                Creator.interiorMenu(draft, oldId)
            end }
        opts[#opts + 1] = { title = T('c_entry_set'), description = i.entry and T('c_set') or T('c_entry_desc'), icon = 'person-walking',
            iconColor = i.entry and '#2ecc71' or '#e67e22', onSelect = function()
                i.entry = here(0.0)
                Creator.interiorMenu(draft, oldId)
            end }
        opts[#opts + 1] = { title = T('c_exit_set'), description = i.exit and T('c_set') or T('c_exit_desc'), icon = 'location-arrow',
            iconColor = i.exit and '#2ecc71' or '#94a3b8', onSelect = function()
                i.exit = here(0.0)
                Creator.interiorMenu(draft, oldId)
            end }
        if i.exit then
            opts[#opts + 1] = { title = T('c_exit_clear'), icon = 'xmark', onSelect = function() i.exit = nil Creator.interiorMenu(draft, oldId) end }
        end
        opts[#opts + 1] = { title = T('c_bays'), description = T('c_interior_bays', #i.bays), icon = 'square-parking', arrow = true,
            iconColor = #i.bays > 0 and '#2ecc71' or '#e67e22', onSelect = function() baysMenu(draft, oldId) end }
        if i.entry then
            opts[#opts + 1] = { title = T('c_tp_inside'), icon = 'person-walking-arrow-right', onSelect = function() tp(i.entry) Creator.interiorMenu(draft, oldId) end }
        end
        if i.door then
            opts[#opts + 1] = { title = T('c_tp_door'), icon = 'person-walking-arrow-loop-left', onSelect = function() tp(i.door) Creator.interiorMenu(draft, oldId) end }
        end
    end
    UI.context({ id = 'blaze_garages_c_interior', title = T('c_interior'), menu = 'blaze_garages_c_edit', options = opts,
        onExit = function() edit(draft, oldId) end })
end

local function save(draft, oldId)
    local ok, res = lib.callback.await('blaze_garages:creatorSave', false, BG.serialize(draft), oldId)
    if ok then
        stopDrawing()
        BG.notify('c_saved', 'success', draft.label)
        Creator.open()
    else
        UI.notify({ title = T('c_not_saved'), description = tostring(res), type = 'error' })
        edit(draft, oldId)
    end
end

function edit(draft, oldId)
    startDrawing(draft)
    previewBarriers(draft, oldId)
    local typeLabel = draft.type
    for _, t in ipairs(TYPES) do if t.value == draft.type then typeLabel = t.label end end
    local who = draft.job and (' · ' .. draft.job) or draft.gang and (' · ' .. draft.gang) or ''
    local opts = {
        { title = T('c_details'), description = ('%s · %s · %s%s'):format(draft.id ~= '' and draft.id or '-', typeLabel, draft.vehicleType, who), icon = 'pen', onSelect = function() detailsInput(draft, oldId) end },
        { title = T('c_zone_box'), description = draft.zone and draft.zone.kind == 'box' and T('c_zone_redraw') or T('c_zone_box_desc'), icon = 'vector-square', onSelect = function()
            local z = boxTool(draft)
            if z then draft.zone = z end
            edit(draft, oldId)
        end },
        { title = T('c_zone_poly'), description = draft.zone and draft.zone.kind == 'poly' and T('c_zone_points', #draft.zone.points) or T('c_zone_poly_desc'), icon = 'draw-polygon', onSelect = function()
            local z = polyTool(draft)
            if z then draft.zone = z end
            edit(draft, oldId)
        end },
        { title = T('c_spawns'), description = T('c_spawns_desc', #draft.spawns), icon = 'location-dot', arrow = true, onSelect = function() spawnsMenu(draft, oldId) end },
        { title = T('c_blip'), description = draft.blip and draft.blip.enabled and T('on') or T('off'), icon = 'map-pin', onSelect = function() blipInput(draft, oldId) end },
    }
    if draft.type ~= 'depot' then
        local i = draft.interior
        opts[#opts + 1] = { title = T('c_interior'), description = i and (BG.Interiors[i.preset] and BG.Interiors[i.preset].label or i.preset) or T('c_interior_desc'),
            icon = 'door-open', arrow = true, onSelect = function() Creator.interiorMenu(draft, oldId) end }
    end
    opts[#opts + 1] = { title = T('c_barriers'), description = T('c_barriers_desc', #(draft.barriers or {})), icon = 'road-barrier', arrow = true,
        onSelect = function() barriersMenu(draft, oldId) end }
    if draft.type == 'job' then
        opts[#opts + 1] = { title = T('c_fleet'), description = T('c_fleet_desc', #draft.fleet), icon = 'shield-halved', arrow = true, onSelect = function() Creator.fleetMenu(draft, oldId) end }
    end
    if draft.zone then
        opts[#opts + 1] = { title = T('c_teleport'), icon = 'person-walking-arrow-right', onSelect = function()
            local c = BG.zoneCenter(draft.zone)
            SetEntityCoords(cache.ped, c.x, c.y, c.z, false, false, false, false)
            edit(draft, oldId)
        end }
    end
    opts[#opts + 1] = { title = T('c_save'), icon = 'floppy-disk', iconColor = '#2ecc71', onSelect = function() save(draft, oldId) end }
    if oldId then
        opts[#opts + 1] = { title = T('c_delete_garage'), description = T('c_delete_desc'), icon = 'trash', iconColor = '#e74c3c', onSelect = function()
            if UI.confirm({ header = T('c_delete_garage'), content = T('c_delete_confirm', draft.label), icon = 'trash' }) then
                lib.callback.await('blaze_garages:creatorDelete', false, oldId)
                stopDrawing()
                Creator.open()
            else
                edit(draft, oldId)
            end
        end }
    end
    opts[#opts + 1] = { title = T('c_discard'), icon = 'xmark', onSelect = function() stopDrawing() Creator.open() end }
    UI.context({ id = 'blaze_garages_c_edit', title = draft.label ~= '' and draft.label or T('c_new'), menu = 'blaze_garages_c_list', options = opts,
        onExit = stopDrawing })
end

function Creator.open()
    if not lib.callback.await('blaze_garages:isAdmin', false) then BG.notify('no_access', 'error') return end
    local opts = {
        { title = showAll and T('c_zones_hide') or T('c_zones_show'), description = T('c_zones_desc'), icon = showAll and 'eye-slash' or 'eye',
            iconColor = showAll and UI.Color.orange or UI.Color.teal, onSelect = function()
                if showAll then stopShowAll() else startShowAll() end
                Creator.open()
            end },
        { title = T('c_new'), description = T('c_new_desc'), icon = 'plus', onSelect = function()
            local b = Config.Creator.blip.car
            edit({ id = '', label = '', type = 'public', vehicleType = 'car', minGrade = 0, enabled = true, spawns = {}, fleet = {},
                blip = { enabled = true, sprite = b.sprite, color = b.color, scale = b.scale } }, nil)
        end },
    }
    local list = {}
    for id, g in pairs(GarageZones.all()) do if g.type ~= 'property' then list[#list + 1] = g end end
    table.sort(list, function(a, b) return a.label < b.label end)
    local me = GetEntityCoords(cache.ped)
    for _, g in ipairs(list) do
        local dist = #(me - BG.zoneCenter(g.zone))
        opts[#opts + 1] = {
            title = g.label, icon = g.type == 'depot' and 'truck-pickup' or g.type == 'job' and 'shield-halved' or g.type == 'gang' and 'users' or 'warehouse',
            description = ('%s · %s · %s%s · %dm'):format(g.id, g.type, g.vehicleType, g.enabled and '' or (' · ' .. T('off')), math.floor(dist)),
            arrow = true, onSelect = function() edit(copy(g), g.id) end,
        }
    end
    UI.context({ id = 'blaze_garages_c_list', title = T('c_title'), options = opts })
end

RegisterNetEvent('blaze_garages:client:creator', function() Creator.open() end)
