-- Barrier arms and automatic gates: they lift / slide open as you drive up and close behind you, and the arms
-- can't be snapped off any more. Uses GTA's own door system (barrier arms and gates are door objects).
-- GTA natives only, no other resource needed. Only runs while you're in a vehicle; on foot it does nothing.
-- A door some other script already put in the door system (a locked police or prison gate...) is left alone.
if not Config.Barriers or not Config.Barriers.enabled then return end

local B = Config.Barriers
local models = {}  -- model hash -> 'barrier' | 'gate'
for _, m in ipairs(B.barriers or {}) do models[joaat(m)] = 'barrier' end
for _, m in ipairs(B.gates or {}) do models[joaat(m)] = 'gate' end

local known = {}   -- door hash -> { coords, kind, open }

local function doorHash(c, model)
    return joaat(('blaze_garages_%d_%d_%d_%d'):format(math.floor(c.x * 10), math.floor(c.y * 10), math.floor(c.z * 10), model))
end

--- Find barrier / gate objects around the car and put them in the door system (once per object)
local function scan(origin)
    local seen = {}
    for _, obj in ipairs(GetGamePool('CObject')) do
        local model = GetEntityModel(obj)
        local kind = models[model]
        if kind then
            local c = GetEntityCoords(obj)
            if #(c - origin) < B.scanRadius then
                local hash = doorHash(c, model)
                seen[hash] = true
                if not known[hash] then
                    -- already in the door system from another script: leave it alone
                    local taken = DoorSystemFindExistingDoor(c.x, c.y, c.z, model)
                    if taken then
                        known[hash] = { skip = true }
                    else
                        AddDoorToSystem(hash, model, c.x, c.y, c.z, false, false, false)
                        DoorSystemSetDoorState(hash, 1, false, false) -- closed
                        DoorSystemSetAutomaticRate(hash, B.speed, false, false)
                        known[hash] = { coords = c, kind = kind, open = false }
                    end
                end
                if not known[hash].skip and B.unbreakable then
                    SetDisableBreaking(obj, true)
                    SetDisableFragDamage(obj, true)
                end
            end
        end
    end
    -- forget doors far behind us
    for hash, d in pairs(known) do
        if not seen[hash] then
            if not d.skip and d.coords and #(d.coords - origin) > B.scanRadius + 20.0 then
                RemoveDoorFromSystem(hash)
                known[hash] = nil
            elseif d.skip then
                known[hash] = nil
            end
        end
    end
end

local function setOpen(hash, d, open)
    if d.open == open then return end
    d.open = open
    if open then
        DoorSystemSetDoorState(hash, 0, false, false)
        DoorSystemSetHoldOpen(hash, true)
        DoorSystemSetOpenRatio(hash, d.kind == 'barrier' and B.barrierRatio or 1.0, false, false)
    else
        DoorSystemSetHoldOpen(hash, false)
        DoorSystemSetOpenRatio(hash, 0.0, false, false)
        DoorSystemSetDoorState(hash, 1, false, false)
    end
end

CreateThread(function()
    local nextScan = 0
    while true do
        local veh = cache.vehicle
        if veh then
            local pos = GetEntityCoords(veh)
            if GetGameTimer() >= nextScan then
                nextScan = GetGameTimer() + 1000
                scan(pos)
            end
            for hash, d in pairs(known) do
                if not d.skip then
                    local dist = #(d.coords - pos)
                    if dist < B.openDistance then setOpen(hash, d, true)
                    elseif dist > B.openDistance + B.closeAfter then setOpen(hash, d, false) end
                end
            end
            Wait(150)
        else
            -- out of the car: close what we opened (once), then sleep
            for hash, d in pairs(known) do
                if not d.skip and d.open and #(d.coords - GetEntityCoords(cache.ped)) > B.openDistance then setOpen(hash, d, false) end
            end
            Wait(1000)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= BG.RES then return end
    for hash, d in pairs(known) do if not d.skip then RemoveDoorFromSystem(hash) end end
end)
