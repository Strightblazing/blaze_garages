-- Interior garages: walk through a door, and your stored vehicles stand in the bays of a GTA interior. Each player
-- gets a private copy (a routing bucket), so one interior serves every garage and every player.
-- Pick a preset in /garagecreator > Interior. The preset is copied into the garage, so you can move, add or delete
-- bays there; 'custom' starts empty: stand inside any interior and set the entry point and the bays yourself.
--   entry: where you stand after walking in (and the exit: press E there)
--   bays:  where vehicles are parked, vec4 with heading
-- Vanilla interiors are always there; DLC interiors need bob74_ipl (or another IPL loader) to load them.

BG.Interiors = {
    garage_mid = {
        label = 'Mid garage (GTA Online)',
        vehicleType = 'car',
        entry = vec4(206.7799, -998.9412, -99.0000, 86.8923),
        bays = {
            vec4(194.4693, -1001.2854, -99.5944, 181.5290),
            vec4(202.2279, -1000.8835, -99.5956, 179.7534),
        },
    },
    garage_high = {
        label = '10-car garage (GTA Online)',
        vehicleType = 'car',
        entry = vec4(237.7881, -1004.9349, -99.0000, 97.2883),
        bays = {
            vec4(224.5825, -1001.2023, -99.5936, 303.7140),
            vec4(224.5841, -996.5183, -99.5940, 308.2179),
            vec4(223.7261, -991.9572, -99.5950, 310.6811),
            vec4(223.5744, -986.9030, -99.5940, 309.8272),
            vec4(223.8099, -981.5557, -99.5934, 311.7174),
        },
    },
    showroom_hall = {
        label = 'Showroom hall (10 bays)',
        vehicleType = 'car',
        entry = vec4(1295.2756, 261.7921, -50.0573, 174.5392),
        bays = {
            vec4(1281.2789, 240.9465, -49.4692, 243.5022),
            vec4(1281.3644, 250.2220, -49.4689, 242.7067),
            vec4(1280.8601, 258.3342, -49.4696, 239.6884),
            vec4(1295.1112, 249.0047, -49.4691, 177.1261),
            vec4(1295.1277, 241.2695, -49.4692, 180.6348),
            vec4(1295.1410, 231.9178, -49.4692, 178.8318),
            vec4(1309.6279, 230.9311, -49.4691, 52.8349),
            vec4(1309.7224, 241.4225, -49.4700, 54.4629),
            vec4(1309.9415, 249.3070, -49.4696, 62.1490),
            vec4(1309.5300, 258.2726, -49.4688, 63.7715),
        },
    },
    hangar = {
        label = 'Aircraft hangar (6 bays)',
        vehicleType = 'air',
        entry = vec4(-1264.9331, -3044.3931, -49.4903, 4.1420),
        bays = {
            vec4(-1276.7047, -2973.7190, -48.4897, 195.8378),
            vec4(-1259.4069, -2973.9412, -48.4897, 145.3174),
            vec4(-1256.5042, -2994.2913, -48.4899, 148.5025),
            vec4(-1275.6095, -2997.0205, -48.4898, 199.9497),
            vec4(-1280.2980, -3018.5117, -48.4901, 238.2952),
            vec4(-1258.7426, -3021.3916, -48.4903, 138.1917),
        },
    },
    -- Import/Export office garage (bob74_ipl). Only the floor's anchor point is known: stand in the garage and add
    -- the bays (and adjust the entry) in the creator.
    ceo_mazebankwest = {
        label = 'Maze Bank West office garage (Import/Export, set bays in game)',
        vehicleType = 'car',
        entry = vec4(-1388.8400, -478.7402, 56.1000, 0.0),
        bays = {},
    },
    ceo_arcadius = {
        label = 'Arcadius office garage (Import/Export, set bays in game)',
        vehicleType = 'car',
        entry = vec4(-191.0133, -579.1428, 135.0000, 0.0),
        bays = {},
    },
    custom = {
        label = 'Custom: set the entry and bays in game',
        vehicleType = 'car',
        bays = {},
    },
}

BG.InteriorOrder = { 'garage_mid', 'garage_high', 'showroom_hall', 'hangar', 'ceo_mazebankwest', 'ceo_arcadius', 'custom' }
