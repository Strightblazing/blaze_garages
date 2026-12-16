-- Money: charge a player (bank, then cash) and pay a society account.
Money = {}

--- Take `amount` from the player: the first account in Config.PayFrom that has enough. Returns true when paid.
function Money.charge(src, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return true end
    local player = exports.qbx_core:GetPlayer(src)
    if not player then return false end
    for _, acc in ipairs(Config.PayFrom) do
        if (player.PlayerData.money[acc] or 0) >= amount then
            if player.Functions.RemoveMoney(acc, amount, reason) then return true, acc end
        end
    end
    return false
end

-- Society deposit, with a line in the account's transaction history (same as Blaze Medical)
local adapters = {
    { res = 'Renewed-Banking', fn = function(acc, amt, t) -- Blaze Banking provides 'Renewed-Banking'
        local ok = exports['Renewed-Banking']:addAccountMoney(acc, amt)
        if ok ~= false then
            pcall(function() exports['Renewed-Banking']:handleTransaction(acc, t.title, amt, t.message, t.from, acc, 'deposit') end)
        end
        return ok
    end },
    { res = 'qb-banking', fn = function(acc, amt, t) return exports['qb-banking']:AddMoney(acc, amt, t.line) end },
    { res = 'fd_banking', fn = function(acc, amt, t) return exports.fd_banking:AddMoney(acc, amt, t.line) end },
    { res = 'okokBanking', fn = function(acc, amt) return exports['okokBanking']:AddMoney(acc, amt) end },
    { res = 'qb-management', fn = function(acc, amt) return exports['qb-management']:AddMoney(acc, amt) end },
}

--- Pay `amount` into a society account. title: 'Impound release', message: 'ABC 123 · Casey Morgan'
function Money.deposit(account, amount, title, message, from)
    amount = math.floor(tonumber(amount) or 0)
    if not account or account == '' or amount <= 0 then return false end
    local t = { title = tostring(title):sub(1, 60), message = tostring(message or title):sub(1, 200), from = from or 'Blaze Garages' }
    t.line = t.title .. (message and (' · ' .. message) or '')
    for _, a in ipairs(adapters) do
        if GetResourceState(a.res) == 'started' then
            local ok, res = pcall(a.fn, account, amount, t)
            if ok and res ~= false then return true end
        end
    end
    print(('^3[%s]^7 Could not pay $%d into society "%s": no banking resource answered.'):format(BG.RES, amount, account))
    return false
end
