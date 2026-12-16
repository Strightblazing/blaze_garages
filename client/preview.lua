-- Spawn preview: a local copy of the car (only you see it) at the spawn point, a slow orbiting camera, then
-- "Take it out?" The copy is deleted either way; the real car is spawned by the server.
Preview = {}

local function cleanup(veh, cam)
    if cam then RenderScriptCams(false, true, 500, true, true) DestroyCam(cam, false) end
    if veh and DoesEntityExist(veh) then DeleteEntity(veh) end
    DisplayRadar(true)
end

---@return boolean takeOut
function Preview.show(g, e)
    local props, model = lib.callback.await('blaze_garages:props', false, g.id, e.id)
    local spawn = g.spawns and g.spawns[1]
    if not props or not spawn then return false end
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then BG.notify('model_missing', 'error') return false end
    lib.requestModel(hash, 10000)

    local veh = CreateVehicle(hash, spawn.x, spawn.y, spawn.z, spawn.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetEntityCollision(veh, false, false)
    FreezeEntityPosition(veh, true)
    SetVehicleOnGroundProperly(veh)
    lib.setVehicleProperties(veh, props)
    SetVehicleDoorsLocked(veh, 2)

    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    local center = GetEntityCoords(veh)
    local min, max = GetModelDimensions(hash)
    local radius = math.max(4.5, #(max - min) * 0.9)
    local angle = spawn.w + 135.0
    local running = true
    DisplayRadar(false)
    RenderScriptCams(true, true, 600, true, true)

    CreateThread(function()
        while running do
            angle = angle + 0.15
            local r = math.rad(angle)
            SetCamCoord(cam, center.x + math.cos(r) * radius, center.y + math.sin(r) * radius, center.z + 1.2)
            PointCamAtCoord(cam, center.x, center.y, center.z + 0.3)
            Wait(0)
        end
    end)

    local yes = UI.confirm({
        header = BG.carName(e),
        content = T('preview_confirm', e.plate, e.fuel, e.engine, e.body),
        icon = 'car', confirm = T('take_out'), cancel = T('back'),
    })
    running = false
    cleanup(veh, cam)
    return yes
end
