-- /garagecreator: admins build and edit garages in game. The client sends a whole garage; the server checks it,
-- saves it to the database and syncs it to every player (no restart).

local TYPES = { public = true, job = true, gang = true, depot = true }
local VTYPES = { car = true, air = true, sea = true }

local function validate(g)
    if type(g) ~= 'table' then return 'bad data' end
    g.id = BG.slug(g.id ~= '' and g.id or g.label)
    if g.id == '' then return 'the garage needs a name' end
    if not g.label or tostring(g.label) == '' then return 'the garage needs a name' end
    g.label = tostring(g.label):sub(1, 60)
    if not TYPES[g.type] then return 'unknown garage type' end
    if not VTYPES[g.vehicleType] then return 'unknown vehicle type' end
    if g.type == 'job' and (not g.job or g.job == '') then return 'a job garage needs a job' end
    if g.type == 'gang' and (not g.gang or g.gang == '') then return 'a gang garage needs a gang' end
    local z = g.zone
    if type(z) ~= 'table' then return 'draw the zone first' end
    if z.kind == 'poly' then
        if type(z.points) ~= 'table' or #z.points < 3 then return 'a poly zone needs at least 3 points' end
    else
        if not z.coords or not z.size or (z.size.x or 0) <= 0 or (z.size.y or 0) <= 0 then return 'draw the zone first' end
    end
    if type(g.spawns) ~= 'table' or #g.spawns == 0 then return 'add at least one spawn point' end
    if type(g.interior) == 'table' then
        if g.type == 'depot' then return 'a depot can\'t have an interior' end
        local i = g.interior
        if not i.entry then return 'interior: set the entry point inside' end
        if type(i.bays) ~= 'table' or #i.bays == 0 then return 'interior: add at least one bay' end
    end
    -- placed barrier arms / gates: models from Config.Barriers only, 20 at most
    local allowed = {}
    for _, m in ipairs(Config.Barriers and Config.Barriers.barriers or {}) do allowed[m] = true end
    for _, m in ipairs(Config.Barriers and Config.Barriers.gates or {}) do allowed[m] = true end
    if type(g.barriers) == 'table' then
        if #g.barriers > 20 then return 'at most 20 barriers / gates per garage' end
        for _, b in ipairs(g.barriers) do
            if not allowed[b.model] then return 'unknown barrier model: ' .. tostring(b.model) end
        end
    end
    for _, f in ipairs(g.fleet or {}) do
        if type(f.model) ~= 'string' or f.model == '' then return 'a fleet vehicle has no model' end
        if f.maxGrade and f.maxGrade < (f.minGrade or 0) then return ('%s: the highest rank is below the lowest'):format(f.label or f.model) end
    end
    local existing = Garages.get(g.id)
    if existing and existing.runtime then return 'that id belongs to a property garage' end
    return nil
end

lib.callback.register('blaze_garages:isAdmin', function(src) return Access.isAdmin(src) end)

lib.callback.register('blaze_garages:creatorSave', function(src, g, oldId)
    if not Access.isAdmin(src) then return false, 'no access' end
    local err = validate(g)
    if err then return false, err end
    if oldId and oldId ~= g.id then
        if Garages.get(g.id) then return false, 'another garage already uses that id' end
        local old = Garages.get(oldId)
        if old and not old.runtime then
            Garages.save(g)
            MySQL.update.await('UPDATE player_vehicles SET garage = ? WHERE garage = ?', { g.id, oldId })
            Garages.list[oldId] = nil
            MySQL.query.await('DELETE FROM blaze_garages WHERE id = ?', { oldId })
            TriggerClientEvent('blaze_garages:client:garage', -1, oldId, nil)
        end
    else
        Garages.save(g)
    end
    BG.log('creator', { actor = src, details = 'saved ' .. g.id })
    return true, g.id
end)

lib.callback.register('blaze_garages:creatorDelete', function(src, id)
    if not Access.isAdmin(src) then return false end
    local g = Garages.get(id)
    if not g or g.runtime then return false end
    Garages.delete(id)
    BG.log('creator', { actor = src, details = 'deleted ' .. id })
    return true
end)

lib.addCommand(Config.Commands.creator, { help = 'Blaze Garages: build and edit garages' }, function(src)
    if not Access.isAdmin(src) then Vehicles.notify(src, 'no_access') return end
    TriggerClientEvent('blaze_garages:client:creator', src)
end)
