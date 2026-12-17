-- Database: creates Blaze Garages' tables and the two columns / indexes it adds to player_vehicles, on every start
-- (everything is "if missing", so it is safe to run again). No SQL file needs importing; install/blaze_garages.sql
-- is the same thing for anyone who prefers to import it.
DB = {}

local function columnExists(tbl, col)
    return MySQL.scalar.await([[SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ? LIMIT 1]], { tbl, col }) ~= nil
end

local function indexExists(tbl, idx)
    return MySQL.scalar.await([[SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ? LIMIT 1]], { tbl, idx }) ~= nil
end

--- true when some index on the table starts with this column (the citizenid foreign key already has one)
local function indexedBy(tbl, col)
    return MySQL.scalar.await([[SELECT 1 FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ? AND SEQ_IN_INDEX = 1 LIMIT 1]], { tbl, col }) ~= nil
end

function DB.setup()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_garages` (
        `id` VARCHAR(64) NOT NULL,
        `data` LONGTEXT NOT NULL,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])

    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_garages_meta` (
        `k` VARCHAR(64) NOT NULL,
        `v` TEXT NULL,
        PRIMARY KEY (`k`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])

    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_garages_impounds` (
        `vehicle_id` INT(11) NOT NULL,
        `reason` VARCHAR(255) NULL,
        `fee` INT(11) NOT NULL DEFAULT 0,
        `release_at` INT(11) NULL,
        `officer` VARCHAR(100) NULL,
        `officer_cid` VARCHAR(50) NULL,
        `society` VARCHAR(50) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`vehicle_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])

    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `blaze_garages_log` (
        `id` INT(11) NOT NULL AUTO_INCREMENT,
        `action` VARCHAR(32) NOT NULL,
        `vehicle_id` INT(11) NULL,
        `plate` VARCHAR(15) NULL,
        `citizenid` VARCHAR(50) NULL,
        `actor` VARCHAR(100) NULL,
        `details` VARCHAR(255) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_bg_log_plate` (`plate`),
        KEY `idx_bg_log_created` (`created_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])

    -- player_vehicles additions
    if not columnExists('player_vehicles', 'nickname') then
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD COLUMN `nickname` VARCHAR(50) NULL DEFAULT NULL')
        print(('^2[%s]^7 Added player_vehicles.nickname'):format(BG.RES))
    end
    if not columnExists('player_vehicles', 'job_owner') then
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD COLUMN `job_owner` VARCHAR(50) NULL DEFAULT NULL')
        print(('^2[%s]^7 Added player_vehicles.job_owner'):format(BG.RES))
    end
    if not columnExists('player_vehicles', 'fakeplate') then -- in Qbox's table already; older ones lack it
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD COLUMN `fakeplate` VARCHAR(50) NULL DEFAULT NULL')
    end
    if not indexedBy('player_vehicles', 'citizenid') then
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_citizenid` (`citizenid`)')
    end
    if not indexExists('player_vehicles', 'idx_bg_garage_state') then
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_garage_state` (`garage`, `state`)')
    end
    if not indexExists('player_vehicles', 'idx_bg_job_owner') then
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_job_owner` (`job_owner`)')
    end
    if not indexExists('player_vehicles', 'idx_bg_fakeplate') then
        MySQL.query.await('ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_fakeplate` (`fakeplate`)')
    end
end

function DB.getMeta(k)
    return MySQL.scalar.await('SELECT v FROM blaze_garages_meta WHERE k = ?', { k })
end

function DB.setMeta(k, v)
    MySQL.query.await('INSERT INTO blaze_garages_meta (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { k, tostring(v) })
end

-- Columns read for a vehicle row everywhere (one place, so every query returns the same shape)
-- dirt and burst tyres come out of the saved props (mods JSON), so menus show them without loading the whole props
DB.VEH_COLS = [[id, citizenid, vehicle, plate, fakeplate, garage, state, fuel, engine, body, depotprice, nickname, job_owner,
    IF(JSON_VALID(mods), JSON_EXTRACT(mods, '$.dirtLevel'), NULL) AS dirt,
    IF(JSON_VALID(mods), JSON_LENGTH(mods, '$.tyres'), NULL) AS tyres]]

--- One vehicle row by id
function DB.vehicle(id)
    return MySQL.single.await(('SELECT %s FROM player_vehicles WHERE id = ?'):format(DB.VEH_COLS), { id })
end

--- The saved props of one vehicle (JSON decoded)
function DB.props(id)
    local mods = MySQL.scalar.await('SELECT mods FROM player_vehicles WHERE id = ?', { id })
    local ok, t = pcall(json.decode, mods or '{}')
    return ok and type(t) == 'table' and t or {}
end
