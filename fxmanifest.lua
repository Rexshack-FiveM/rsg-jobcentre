fx_version 'cerulean'
game 'gta5'
name 'rsg-jobcentre'
author 'RexShack'
version '1.3.0'
repository 'https://github.com/Rexshack-FiveM/rsg-jobcentre'
description 'RSG job centre for FiveM for GTA V Enhanced: applications, limited positions, weekly job reports with promotion and dismissal, holidays, public reviews and staffing by funding'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_scripts { 'client/main.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/score.lua', 'server/main.lua', 'server/hiring.lua', 'server/holidays.lua', 'server/reviews.lua', 'server/report.lua', 'server/panel.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'oxmysql' }
