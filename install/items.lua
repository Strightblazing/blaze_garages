-- Add these to ox_inventory/data/items.lua (or replace the old op-garages entries with the same names),
-- and copy install/images/*.png into ox_inventory/web/images/.
-- Blaze Garages removes the item itself when the action works, so ox_inventory must not consume it.

    ['fakeplate'] = {
        label = 'Fake Plate',
        weight = 1500,
        stack = true,
        close = true,
        consume = 0,
        description = 'A plate that is not yours. Put it on your own car.',
        client = { event = 'blaze_garages:useFakePlate' },
    },

    ['fakeplate_remover'] = {
        label = 'Original Plate',
        weight = 1500,
        stack = true,
        close = true,
        consume = 0,
        description = 'Puts your car\'s real plate back on.',
        client = { event = 'blaze_garages:removeFakePlate' },
    },

    ['car_contract'] = {
        label = 'Car Contract',
        weight = 100,
        stack = true,
        close = true,
        consume = 0,
        description = 'Sell your car to someone next to you. Both sign.',
        client = { event = 'blaze_garages:useContract' },
    },
