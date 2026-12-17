fx_version 'cerulean'
use_experimental_fxv2_oal 'yes'
lua54 'yes'
game 'gta5'

name 'blaze_garages'
author 'Blaze Scriptworks'
version '1.0.0'
repository 'Strightblazing/blaze_garages'
license 'GPL-3.0-or-later'
description 'Simple Qbox garages: public, job, gang, property and depot garages, police impound and an in-game creator. ox_lib menus, Lation UI when it runs.'

-- Other resources keep calling exports.qbx_garages:* (qbx_properties, sd-phone) and Blaze Garages answers.
-- Do not run qbx_garages, op-garages or another garage script next to this one.
provide 'qbx_garages'

-- qbx_vehicles is needed too, but it's server-only: listed here, players' games would refuse to start this resource.
-- The server checks it on start instead (server/compat.lua).
dependencies {
    'ox_lib',
    'oxmysql',
    'qbx_core',
}

ox_lib 'locale'

files {
    'locales/*.json',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@qbx_core/modules/lib.lua',
    'config.lua',
    'shared/util.lua',
    'shared/interiors.lua',
    'shared/starter.lua',
    'shared/economy.lua', -- fees from Blaze Economy when it's running
    'bridge/ui.lua',
}

client_scripts {
    '@qbx_core/modules/playerdata.lua',
    'client/util.lua',
    'client/zones.lua',
    'client/menu.lua',
    'client/preview.lua',
    'client/park.lua',
    'client/interior.lua',
    'client/barriers.lua',
    'client/mycars.lua',
    'client/impound.lua',
    'client/items.lua',
    'client/creator.lua',
    'client/admin.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/db.lua',
    'server/logs.lua',
    'server/money.lua',
    'server/keys.lua',
    'server/garages.lua',
    'server/access.lua',
    'server/vehicles.lua',
    'server/fleet.lua',
    'server/interior.lua',
    'server/depot.lua',
    'server/mycars.lua',
    'server/items.lua',
    'server/creator.lua',
    'server/admin.lua',
    'server/compat.lua',
    'server/version.lua',
}
