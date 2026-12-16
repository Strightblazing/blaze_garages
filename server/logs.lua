-- Log lines go to the blaze_garages_log table (and the server console with Config.Debug). No Discord webhook ships
-- with the resource; servers that want one can add it in Log() below.

--- Name a player for logs: 'Casey Morgan (ABC12345)'
function BG.name(src)
    local p = exports.qbx_core:GetPlayer(src)
    if not p then return ('id %s'):format(src) end
    local c = p.PlayerData.charinfo or {}
    return ('%s %s (%s)'):format(c.firstname or '?', c.lastname or '?', p.PlayerData.citizenid)
end

---@param action string 'park' | 'takeout' | 'impound' | 'release' | 'transfer' | 'give' | 'contract' | 'fakeplate' | 'creator' ...
---@param data table { vehicleId?, plate?, citizenid?, actor? (source or text), details? }
function BG.log(action, data)
    data = data or {}
    local actor = data.actor
    if type(actor) == 'number' then actor = BG.name(actor) end
    MySQL.insert('INSERT INTO blaze_garages_log (action, vehicle_id, plate, citizenid, actor, details) VALUES (?, ?, ?, ?, ?, ?)', {
        action, data.vehicleId, data.plate and tostring(data.plate):sub(1, 15),
        data.citizenid, actor and tostring(actor):sub(1, 100), data.details and tostring(data.details):sub(1, 255),
    })
    BG.debug(action, data.plate or '', actor or '', data.details or '')
end
