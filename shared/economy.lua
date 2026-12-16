-- Blaze Economy: when blaze_economy is running, the fees in Config.Prices come from it (GlobalState.blazeEconomy,
-- refreshed whenever the owner applies new prices). config.lua's Config.Prices stays as the fallback, so Blaze Garages
-- works the same when blaze_economy is stopped. Off: Config.Economy = false.
-- Which economy price each fee takes:
local MAP = {
    depot = 'tow_call',          -- car left out / destroyed -> depot
    transfer = 'garage_transfer',
    impound = 'impound_release', -- police impound release
}

local base = {}
for k, v in pairs(Config.Prices or {}) do base[k] = v end

local function apply(e)
    local prices = Config.Economy ~= false and type(e) == 'table' and e.prices or nil
    for key, id in pairs(MAP) do
        Config.Prices[key] = prices and tonumber(prices[id]) or base[key]
    end
end

apply(GlobalState.blazeEconomy)
AddStateBagChangeHandler('blazeEconomy', 'global', function(_, _, value) apply(value) end)

-- Tell Blaze Economy what Blaze Garages charges on its own, so its preview shows "now -> after apply" (server only)
if BG.SERVER then
    local function report()
        if GetResourceState('blaze_economy') ~= 'started' then return end
        local own = {}
        for key, id in pairs(MAP) do own[id] = base[key] end
        pcall(function() exports.blaze_economy:ReportPrices(own, 'Blaze Garages config') end)
    end
    CreateThread(function() Wait(2000) report() end)
    AddEventHandler('onResourceStart', function(res) if res == 'blaze_economy' then SetTimeout(1500, report) end end)
end
