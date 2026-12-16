-- Blaze Garages creates all of this by itself on the first start. Import this file only if you prefer to.
-- It needs Qbox's player_vehicles table (qbx_vehicles) to exist.

CREATE TABLE IF NOT EXISTS `blaze_garages` (
    `id` VARCHAR(64) NOT NULL,
    `data` LONGTEXT NOT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `blaze_garages_meta` (
    `k` VARCHAR(64) NOT NULL,
    `v` TEXT NULL,
    PRIMARY KEY (`k`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `blaze_garages_impounds` (
    `vehicle_id` INT(11) NOT NULL,
    `reason` VARCHAR(255) NULL,
    `fee` INT(11) NOT NULL DEFAULT 0,
    `release_at` INT(11) NULL,
    `officer` VARCHAR(100) NULL,
    `officer_cid` VARCHAR(50) NULL,
    `society` VARCHAR(50) NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`vehicle_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `blaze_garages_log` (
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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- player_vehicles additions (skip any line whose column / index you already have)
ALTER TABLE `player_vehicles` ADD COLUMN `nickname` VARCHAR(50) NULL DEFAULT NULL;
ALTER TABLE `player_vehicles` ADD COLUMN `job_owner` VARCHAR(50) NULL DEFAULT NULL;
ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_garage_state` (`garage`, `state`);
ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_job_owner` (`job_owner`);
ALTER TABLE `player_vehicles` ADD INDEX `idx_bg_fakeplate` (`fakeplate`);
