Config = {}

-- UI library: 'auto' (Lation UI when lation_ui is running), true (always Lation), false (always ox_lib)
Config.Lation = 'auto'
Config.NotifyPosition = 'top'
Config.ProgressStyle = 'circle' -- ox_lib only: 'circle' or 'bar'

-- Startup banner + GitHub release check
Config.VersionCheck = true

-- Admins (this ACE) can use /garagecreator and /garagecheck. Give it in server.cfg:
--   add_ace group.admin blaze_garages.admin allow
Config.AdminAce = 'blaze_garages.admin'

Config.Commands = {
    creator = 'garagecreator', -- the in-game creator (admins)
    admin = 'garageadmin',     -- admin menu: find, fix, delete and give vehicles, overview, cleanup, logs (admins)
    check = 'garagecheck',     -- /garagecheck <plate>: open the admin menu on one vehicle (admins)
    mycars = 'mycars',         -- where are my vehicles (everyone); false turns it off
}

---------------------------------------------------------------------------------------------------
-- Garages
---------------------------------------------------------------------------------------------------
-- First start only: add the standard Qbox garage locations (public lots, hangars, boathouses, gang garages, the
-- police garage and the three depots) so the server has garages right away. Edit or delete them in /garagecreator.
-- Set false before the first start to begin with no garages.
Config.StarterGarages = true

-- A car whose garage no longer exists (removed garage, or a value left by an old garage script) shows in this
-- garage. Must be a public car garage id. pickle_dealerships and Qbox's vehicle shop save new cars to 'pillboxgarage'.
Config.DefaultGarage = 'pillboxgarage'

-- How players use a garage they're standing in. Both can be on.
Config.Interact = {
    key = true,      -- '[E] Open garage' / '[E] Park vehicle' while inside the zone
    keybind = 'E',   -- players can rebind it in Settings > Key Bindings > FiveM
    radial = true,   -- 'Open garage' / 'Park vehicle' in the radial menu while inside the zone (ox_lib radial, also qbx_radialmenu)
}

Config.Spawn = {
    warpIn = true,           -- put the player in the driver seat
    engineOn = false,
    locked = false,          -- lock the doors when it spawns
    clearRadius = 2.5,       -- a spawn point is busy when a vehicle is this close (metres); the next free one is used
    preview = true,          -- 'Preview' button in the vehicle menu: look at the car before taking it out
}

-- Interior garages (set per garage in /garagecreator > Interior): walk in through a door and your stored vehicles
-- stand in the bays of a GTA interior; get in one and drive it out. Each player gets a private copy.
Config.Interior = {
    doorRadius = 1.5,   -- how close to the door '[E] Enter garage' shows
    maxCars = 40,       -- most vehicles loaded when you walk in (more than the bays: '[E] at the exit' shows the next ones)
    infoCard = true,    -- walk up to a car: name, plate, fuel, engine, body, dirt, tyres and upgrades
    infoRange = 3.0,    -- metres
    driveToExit = true, -- get in a car and drive it to the green exit marker to come out outside (false: getting in drives you out at once)
    exitRadius = 3.0,   -- metres around the exit point that count as driving out
}

-- Barrier arms and automatic gates: lift / slide open as you drive up, close behind you, and the arms can't be
-- snapped off. GTA's own door system only (no other resource). Runs only while you're in a vehicle.
-- Gates on this list open for everyone who drives up, so keep police / prison / military gates off it.
Config.Barriers = {
    enabled = true,
    openDistance = 12.0,  -- metres: opens when your vehicle is this close
    closeAfter = 6.0,     -- closes once you're this much further away
    scanRadius = 45.0,    -- looks for barriers / gates this far around your vehicle (once a second)
    speed = 1.0,          -- how fast they move
    barrierRatio = 1.0,   -- open position of the arms; set -1.0 if an arm swings down instead of up
    unbreakable = true,   -- arms can't be snapped off when hit
    barriers = {          -- arm barriers (car parks, garages, toll gates)
        'prop_sec_barrier_ld_01a', 'prop_sec_barrier_ld_02a',
        'prop_sec_barier_01a', 'prop_sec_barier_02a', 'prop_sec_barier_02b',
        'prop_sec_barier_03a', 'prop_sec_barier_03b', 'prop_sec_barier_04a', 'prop_sec_barier_04b',
    },
    gates = {             -- sliding / swinging vehicle gates (commercial lots, car parks)
        'prop_lrggate_01c_l', 'prop_lrggate_01c_r', 'prop_lrggate_02a',
        'prop_facgate_01', 'prop_facgate_07b', 'prop_facgate_08',
    },
}

-- Saving: the server saves every vehicle that is out (fuel, engine, body) this often, and on resource stop and
-- server shutdown. Full mods are saved when the car is parked.
Config.AutoSaveMinutes = 5

-- Fuel: read from and written to the 'fuel' statebag (Blaze Fuel, ox_fuel, and most Qbox fuel scripts).
-- 'auto' also calls the fuel script's SetFuel export on spawn when one of these is running.
Config.Fuel = 'auto' -- 'auto', 'statebag' (statebag only), or a resource name ('LegacyFuel', 'cdn-fuel', 'ps-fuel'...)

-- Vehicle keys given when a car comes out: 'auto' (samy_vehiclekeys, qbx_vehiclekeys, qs-vehiclekeys, wasabi_carlock,
-- MrNewbVehicleKeys), a resource name, 'custom' (Config.CustomKeys) or false.
Config.Keys = 'auto'
Config.CustomKeys = function(source, plate, vehicle) end

---------------------------------------------------------------------------------------------------
-- Money (fees follow Blaze Economy when it runs; these are the fallback)
---------------------------------------------------------------------------------------------------
Config.Economy = true -- false: always use the prices below
Config.Prices = {
    depot = 500,      -- getting back a car left out at a restart, destroyed or deleted
    transfer = 250,   -- moving a stored car to another garage
    impound = 1500,   -- police impound release fee (the officer can change it, within the limits below)
}
-- The depot fee goes up with damage: + this % of the depot fee for every 10% of engine/body damage (0 = off)
Config.DamageFeePercent = 10
Config.MaxDepotFee = 5000
-- Pay order: bank first, then cash
Config.PayFrom = { 'bank', 'cash' }
-- Which society account receives the money (nil = the money is just removed). Uses Blaze Banking / Renewed-Banking,
-- qb-banking, fd_banking, okokBanking or qb-management.
Config.Society = {
    depot = nil,          -- e.g. 'mechanic' or 'tow'
    transfer = nil,
    impound = 'officer',  -- 'officer' = the impounding officer's job account; or an account name, or nil
}

---------------------------------------------------------------------------------------------------
-- Job garages
---------------------------------------------------------------------------------------------------
Config.Fleet = {
    maxOutPerPlayer = 2,  -- fleet vehicles one player may have out at once (0 = no limit)
    deleteOnLeave = true, -- remove a player's empty fleet vehicles when they leave the server
    deleteOffDuty = true, -- ... and when they go off duty
    platePrefix = true,   -- fleet plates start with the entry's prefix (e.g. LSPD) + random numbers
    -- Blaze Mechanic (when it runs): fleet vehicles with "Open Customize" ticked in the creator open its Customize menu
    -- this long after you get in. enabled = false turns it off for every garage.
    mechanic = { enabled = true, delay = 2500 },
}

---------------------------------------------------------------------------------------------------
-- Police impound
---------------------------------------------------------------------------------------------------
Config.Impound = {
    jobs = { police = 0, sheriff = 0, bcso = 0, sasp = 0 }, -- job = lowest grade that may impound
    requireDuty = true,
    target = true,    -- 'Impound vehicle' on vehicles (ox_target)
    radial = true,    -- 'Impound vehicle' in the radial menu while near a vehicle (on duty police only)
    progress = 5000,  -- ms; 0 = instant
    minFee = 0,
    maxFee = 25000,
    maxHoldHours = 72, -- longest hold an officer can set (0 = holds off)
    reasons = {
        'Illegally parked', 'Abandoned', 'Evidence', 'Reckless driving', 'Unregistered / no insurance',
        'Used in a crime', 'Blocking traffic',
    },
}

---------------------------------------------------------------------------------------------------
-- Owner tools
---------------------------------------------------------------------------------------------------
Config.Transfer = true   -- move a stored car to another public garage (fee: Config.Prices.transfer)
Config.GiveVehicle = true -- give a stored car to a nearby player (they confirm)
Config.Rename = true      -- name your car; the name shows in menus
Config.RenameMaxLength = 24

-- Items (ox_inventory): fake plates and car contracts. Point the items at these events in ox_inventory/data/items.lua
-- (see install/items.lua). false turns an item off.
Config.Items = {
    fakeplate = 'fakeplate',                -- put a fake plate on your car (the real plate stays on file)
    fakeplateRemover = 'fakeplate_remover', -- put the real plate back
    contract = 'car_contract',              -- sell your car to a nearby player; both sign
    contractMaxPrice = 10000000,
}

---------------------------------------------------------------------------------------------------
-- Creator
---------------------------------------------------------------------------------------------------
Config.Creator = {
    wallAlpha = 70,     -- zone preview: see-through coloured walls (0-255)
    floorAlpha = 45,    -- zone preview: coloured floor (0-255)
    zoneHeight = 6.0,       -- default zone height (metres)
    boxSize = { car = 12.0, air = 30.0, sea = 25.0 },
    blip = {                -- default blip per vehicle type / garage type
        car = { sprite = 357, color = 3, scale = 0.7 },
        air = { sprite = 360, color = 3, scale = 0.7 },
        sea = { sprite = 356, color = 3, scale = 0.7 },
        depot = { sprite = 68, color = 3, scale = 0.7 },
    },
}

-- Debug: draw zones, print extra lines
Config.Debug = false
