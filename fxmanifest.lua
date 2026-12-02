fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Yecoyz'
description 'Multijob: keep several jobs, switch between them, go on duty, quit, find work. Standalone menu and a yecoyz_tablet app'
version '1.0.0'

shared_scripts {
    '@yecoyz_core/import.lua',
    'config.lua',
    'shared/*.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'open/server.lua',
    'server/db.lua',
    'server/jobs.lua',
    'server/qbox.lua',
    'server/integrations.lua',
    'server/players.lua',
    'server/actions.lua',
    'server/callbacks.lua',
    'server/admin.lua',
    'server/api.lua',
    'server/dev.lua',
}

client_scripts {
    'open/client.lua',
    'client/main.lua',
    'client/nui.lua',
    'client/tablet.lua',
    'client/dev.lua',
}

ui_page 'web/dist/index.html'

files {
    'web/dist/index.html',
    'web/dist/assets/*',
    'locales/*.json',
}

dependencies {
    'yecoyz_core',
    'oxmysql',
}
