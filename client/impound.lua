-- Police impound: from ox_target on a vehicle, from the radial menu (on-duty police near a vehicle), or from any
-- police script through exports.blaze_garages:OpenImpoundMenu(vehicle). All three open the same form.
Impound = {}

local function allowed()
    local pd = BG.pd()
    local min = pd.job and Config.Impound.jobs[pd.job.name]
    if min == nil then return false end
    if (pd.job.grade and pd.job.grade.level or 0) < min then return false end
    if Config.Impound.requireDuty and not pd.job.onduty then return false end
    return true
end
Impound.allowed = allowed

function Impound.open(veh)
    veh = veh or BG.closestVehicle(5.0)
    if not veh or veh == 0 or not DoesEntityExist(veh) then BG.notify('no_vehicle_near', 'error') return end
    if not allowed() then BG.notify('no_access', 'error') return end

    local reasons = {}
    for _, r in ipairs(Config.Impound.reasons) do reasons[#reasons + 1] = { value = r, label = r } end
    local rows = {
        { type = 'select', label = T('impound_reason_label'), options = reasons, required = true, default = reasons[1] and reasons[1].value },
        { type = 'input', label = T('impound_note'), description = T('impound_note_desc'), max = 120 },
        { type = 'number', label = T('impound_fee'), default = Config.Prices.impound, min = Config.Impound.minFee, max = Config.Impound.maxFee },
    }
    if (Config.Impound.maxHoldHours or 0) > 0 then
        rows[#rows + 1] = { type = 'number', label = T('impound_hold'), description = T('impound_hold_desc', Config.Impound.maxHoldHours),
            default = 0, min = 0, max = Config.Impound.maxHoldHours }
    end
    local res = UI.input(T('impound_title', GetVehicleNumberPlateText(veh)), rows)
    if not res then return end
    local reason = res[1] or ''
    if res[2] and res[2] ~= '' then reason = reason .. ' - ' .. res[2] end

    if (Config.Impound.progress or 0) > 0 then
        local ok = UI.progress({
            duration = Config.Impound.progress, label = T('impounding'), canCancel = true, useWhileDead = false,
            disable = { move = true, car = true, combat = true },
            anim = { scenario = 'WORLD_HUMAN_CLIPBOARD' },
        })
        ClearPedTasks(cache.ped)
        if not ok then return end
    end
    if not DoesEntityExist(veh) then return end
    lib.callback.await('blaze_garages:impound', false, NetworkGetNetworkIdFromEntity(veh),
        { reason = reason, fee = tonumber(res[3]), holdHours = tonumber(res[4]) or 0 })
end

exports('OpenImpoundMenu', Impound.open)
exports('CanImpound', allowed)

-- ox_target -----------------------------------------------------------------------------------------
if Config.Impound.target then
    CreateThread(function()
        if GetResourceState('ox_target') ~= 'started' then return end
        exports.ox_target:addGlobalVehicle({ {
            name = 'blaze_garages_impound', icon = 'fas fa-truck-pickup', label = T('impound_target'), distance = 3.0,
            canInteract = function() return allowed() end,
            onSelect = function(data) Impound.open(data.entity) end,
        } })
    end)
end

-- Radial (on-duty police only) -----------------------------------------------------------------------
local radialOn = false
local function refreshRadial()
    if not Config.Impound.radial then return end
    local want = allowed()
    if want == radialOn then return end
    radialOn = want
    if want then
        lib.addRadialItem({ id = 'blaze_garages_impound', icon = 'truck-pickup', label = T('impound_target'),
            onSelect = function() Impound.open() end })
    else
        lib.removeRadialItem('blaze_garages_impound')
    end
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(1000, refreshRadial) end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function() SetTimeout(250, refreshRadial) end)
RegisterNetEvent('QBCore:Client:SetDuty', function() SetTimeout(250, refreshRadial) end)
CreateThread(function() if LocalPlayer.state.isLoggedIn then Wait(1000) refreshRadial() end end)

AddEventHandler('onResourceStop', function(res)
    if res == BG.RES and GetResourceState('ox_target') == 'started' then
        pcall(function() exports.ox_target:removeGlobalVehicle('blaze_garages_impound') end)
    end
end)
