-- Job garages: fleet vehicles (spawned from the garage's list, not owned, deleted when parked) and owned job
-- vehicles (a player car a boss hands to the job; it is stored and saved like any owned car, for the whole job).
Fleet = {}

local out = {} -- entity -> { src, job, garage }

function Fleet.isFleet(veh) return Entity(veh).state.blazeFleet ~= nil end

local function grade(pd) return pd.job.grade and pd.job.grade.level or 0 end

--- Is this grade inside the vehicle's rank range? (minGrade .. maxGrade; no maxGrade = and up)
local function inRange(f, lvl)
    return lvl >= (f.minGrade or 0) and (not f.maxGrade or lvl <= f.maxGrade)
end

--- A grade's name from qbx_core ('Sergeant'), or its number
local function gradeName(job, lvl)
    local j = exports.qbx_core:GetJob(job)
    local gr = j and j.grades and (j.grades[lvl] or j.grades[tostring(lvl)])
    return gr and gr.name or tostring(lvl)
end

--- 'Sergeant', 'Officer - Sergeant' or 'Officer and up'
function Fleet.rankText(job, f)
    local lo = gradeName(job, f.minGrade or 0)
    if not f.maxGrade then return T('rank_and_up', lo) end
    if f.maxGrade == (f.minGrade or 0) then return lo end
    return ('%s - %s'):format(lo, gradeName(job, f.maxGrade))
end

--- Ranks of a job for the creator: { { value = level, label = 'level · name' } } (admins)
lib.callback.register('blaze_garages:jobGrades', function(src, job)
    if not Access.isAdmin(src) then return nil end
    local j = exports.qbx_core:GetJob(job)
    if not j or not j.grades then return nil end
    local out = {}
    for lvl, gr in pairs(j.grades) do
        local n = tonumber(lvl)
        if n then out[#out + 1] = { value = n, name = gr.name or tostring(n) } end
    end
    table.sort(out, function(a, b) return a.value < b.value end)
    return out
end)

function Fleet.listFor(src, g)
    if g.type ~= 'job' then return {} end
    local pd = Access.data(src)
    local list = {}
    for i, f in ipairs(g.fleet or {}) do
        if BG.modelGarageType(f.model) == g.vehicleType or not BG.vehicleInfo(f.model) then
            list[#list + 1] = {
                index = i, model = f.model, label = f.label or BG.vehicleLabel(f.model), minGrade = f.minGrade or 0, maxGrade = f.maxGrade,
                allowed = inRange(f, grade(pd)), rank = Fleet.rankText(g.job, f), customize = f.customize == true,
            }
        end
    end
    return list
end

local function countFor(src)
    local n = 0
    for veh, f in pairs(out) do
        if DoesEntityExist(veh) then
            if f.src == src then n = n + 1 end
        else
            out[veh] = nil
        end
    end
    return n
end

local function plateFor(prefix)
    prefix = tostring(prefix or ''):upper():gsub('[^%w]', ''):sub(1, 4)
    local digits = 8 - #prefix
    for _ = 1, 10 do
        local p = prefix
        for _ = 1, digits do p = p .. math.random(0, 9) end
        if not MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? LIMIT 1', { p }) then return p end
    end
    return prefix .. tostring(math.random(10 ^ (digits - 1), 10 ^ digits - 1))
end

lib.callback.register('blaze_garages:fleetSpawn', function(src, garageId, index)
    local g, why = Access.useGarage(src, garageId)
    if not g then Vehicles.notify(src, why) return false end
    if g.type ~= 'job' then return false end
    local f = g.fleet and g.fleet[tonumber(index) or 0]
    local pd = Access.data(src)
    if not f then return false end
    if not inRange(f, grade(pd)) then Vehicles.notify(src, 'rank_only', 'error', Fleet.rankText(g.job, f)) return false end
    local max = Config.Fleet.maxOutPerPlayer or 0
    if max > 0 and countFor(src) >= max then Vehicles.notify(src, 'fleet_limit', 'error', max) return false end
    local spawn = Vehicles.freeSpawn(g)
    if not spawn then Vehicles.notify(src, 'spawn_blocked') return false end

    local plate = plateFor(Config.Fleet.platePrefix and f.plate or '')
    local props = { plate = plate, fuelLevel = f.fuel or 100.0 }
    if f.livery then props.modLivery = f.livery; props.livery = f.livery end
    if f.color1 then props.color1 = f.color1 end
    if f.color2 then props.color2 = f.color2 end
    if type(f.extras) == 'table' and #f.extras > 0 then
        -- f.extras lists the extras to turn ON; every other extra goes off (ox_lib: 0 = on, 1 = off)
        props.extras = {}
        for id = 0, 20 do props.extras[tostring(id)] = 1 end
        for _, id in ipairs(f.extras) do props.extras[tostring(id)] = 0 end
    end

    local veh = Vehicles.spawn(src, g, f.model, props, spawn)
    if not veh then Vehicles.notify(src, 'spawn_failed') return false end
    Entity(veh).state:set('persisted', nil, true) -- fleet vehicles never respawn
    Entity(veh).state:set('blazeFleet', { job = g.job, garage = g.id }, true)
    out[veh] = { src = src, job = g.job, garage = g.id }
    Keys.setFuel(veh, f.fuel or 100, src)
    Keys.give(src, plate, veh)
    BG.log('fleet', { plate = plate, actor = src, details = ('%s from %s'):format(f.model, g.id) })
    return true
end)

--- Park (= return) a fleet vehicle: any job garage of the same job takes it back
function Fleet.park(src, g, veh)
    local info = Entity(veh).state.blazeFleet
    local pd = Access.data(src)
    if g.type ~= 'job' or not info or info.job ~= g.job or pd.job.name ~= g.job then
        Vehicles.notify(src, 'fleet_wrong_garage') return false
    end
    out[veh] = nil
    Vehicles.remove(veh)
    Vehicles.notify(src, 'fleet_returned', 'success')
    return true
end

--- Remove a player's EMPTY fleet vehicles (left the server / off duty / changed job)
local function cleanup(src)
    for veh, f in pairs(out) do
        if f.src == src then
            if DoesEntityExist(veh) then
                local empty = true
                for seat = -1, 6 do if GetPedInVehicleSeat(veh, seat) ~= 0 then empty = false break end end
                if empty then Vehicles.remove(veh) out[veh] = nil end
            else
                out[veh] = nil
            end
        end
    end
end

AddEventHandler('playerDropped', function()
    if Config.Fleet.deleteOnLeave then cleanup(source) end
end)
AddEventHandler('QBCore:Server:SetDuty', function(src, onDuty)
    if Config.Fleet.deleteOffDuty and not onDuty then cleanup(src) end
end)
AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job)
    for _, f in pairs(out) do
        if f.src == src and job and job.name ~= f.job then cleanup(src) return end
    end
end)

---------------------------------------------------------------------------------------------------
-- Owned job vehicles (bosses)
---------------------------------------------------------------------------------------------------
local function bossAt(src, garageId)
    local g, why = Access.useGarage(src, garageId)
    if not g then Vehicles.notify(src, why) return nil end
    local pd = Access.data(src)
    if g.type ~= 'job' or pd.job.name ~= g.job or not pd.job.isboss then Vehicles.notify(src, 'boss_only') return nil end
    return g, pd
end

--- The boss's own stored cars that could be handed to the job
lib.callback.register('blaze_garages:jobCandidates', function(src, garageId)
    local g, pd = bossAt(src, garageId)
    if not g then return nil end
    local rows = MySQL.query.await(('SELECT %s FROM player_vehicles WHERE citizenid = ? AND job_owner IS NULL AND state = 1'):format(DB.VEH_COLS), { pd.citizenid }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        if BG.modelGarageType(r.vehicle) == g.vehicleType then list[#list + 1] = Vehicles.entry(r, false) end
    end
    return list
end)

lib.callback.register('blaze_garages:jobAssign', function(src, garageId, id)
    local g, pd = bossAt(src, garageId)
    if not g then return false end
    local changed = MySQL.update.await('UPDATE player_vehicles SET job_owner = ?, garage = ? WHERE id = ? AND citizenid = ? AND job_owner IS NULL AND state = 1',
        { g.job, g.id, id, pd.citizenid })
    if changed == 1 then
        BG.log('job_assign', { vehicleId = id, citizenid = pd.citizenid, actor = src, details = g.job })
        Vehicles.notify(src, 'job_assigned', 'success')
        return true
    end
    return false
end)

--- Give a job vehicle back to its registered owner (it goes to the default garage)
lib.callback.register('blaze_garages:jobRelease', function(src, garageId, id)
    local g = bossAt(src, garageId)
    if not g then return false end
    local fallback = Garages.fallbackFor(g.vehicleType) or g.id
    local changed = MySQL.update.await('UPDATE player_vehicles SET job_owner = NULL, garage = ? WHERE id = ? AND job_owner = ? AND state = 1',
        { fallback, id, g.job })
    if changed == 1 then
        BG.log('job_release', { vehicleId = id, actor = src, details = g.job .. ' -> ' .. fallback })
        Vehicles.notify(src, 'job_released', 'success', Garages.get(fallback) and Garages.get(fallback).label or fallback)
        return true
    end
    return false
end)
