-- Who may use a garage, and is the player actually standing in it. Every server action checks both.
Access = {}

function Access.data(src)
    local p = exports.qbx_core:GetPlayer(src)
    return p and p.PlayerData
end

function Access.isAdmin(src)
    return IsPlayerAceAllowed(src, Config.AdminAce) or IsPlayerAceAllowed(src, 'command')
end

--- Job / gang check shared by job garages and the impound
function Access.jobOk(pd, job, minGrade, requireDuty)
    if not pd or not job or pd.job.name ~= job then return false end
    if (pd.job.grade and pd.job.grade.level or 0) < (tonumber(minGrade) or 0) then return false end
    if requireDuty and not pd.job.onduty then return false end
    return true
end

---@return boolean ok, string? reason (locale key)
function Access.can(src, g)
    if not g or not g.enabled then return false, 'garage_closed' end
    local pd = Access.data(src)
    if not pd then return false, 'no_access' end
    if g.type == 'job' then
        if not Access.jobOk(pd, g.job, g.minGrade, false) then return false, 'no_access' end
        if g.requireDuty and not pd.job.onduty then return false, 'need_duty' end
    elseif g.type == 'gang' then
        if not pd.gang or pd.gang.name ~= g.gang or (pd.gang.grade and pd.gang.grade.level or 0) < (g.minGrade or 0) then
            return false, 'no_access'
        end
    elseif g.type == 'property' then
        local fn = Garages.runtimeAccess(g.id)
        if fn then
            local ok, res = pcall(fn, src)
            if not ok or not res then return false, 'no_access' end
        end
        if g.job and pd.job.name ~= g.job then return false, 'no_access' end
    end
    return true
end

--- Is the player (or a vehicle) inside the garage zone? A few metres of leeway for lag.
function Access.inside(g, coords)
    return g and BG.inZone(g.zone, coords, 4.0)
end

function Access.playerInside(src, g)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and Access.inside(g, GetEntityCoords(ped))
end

--- Both checks; returns the garage when the player may use it here, or nil + reason
function Access.useGarage(src, id)
    local g = Garages.get(id)
    if not g then return nil, 'garage_closed' end
    local ok, why = Access.can(src, g)
    if not ok then return nil, why end
    if not Access.playerInside(src, g) then return nil, 'too_far' end
    return g
end

--- Garages this player can use (for transfers and the client list)
lib.callback.register('blaze_garages:canUse', function(src, id)
    local g = Garages.get(id)
    local ok, why = Access.can(src, g)
    return ok, why
end)
