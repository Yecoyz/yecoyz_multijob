-- The jobs menu on its own (/jobs and a key), messages, and the locale for Lua and the UI.
MJ = { open = false, tabletVisible = false }
local RES = GetCurrentResourceName()

local function loadLocale(name)
    local raw = LoadResourceFile(RES, ('locales/%s.json'):format(name))
    local ok, data = pcall(json.decode, raw or '')
    return ok and type(data) == 'table' and data or {}
end

local locale = loadLocale('en')
if Config.Locale ~= 'en' then
    for key, text in pairs(loadLocale(Config.Locale)) do locale[key] = text end
end
MJ.locale = locale

function MJ.L(key, ...)
    local text = locale[key] or key
    if select('#', ...) > 0 then
        local ok, formatted = pcall(string.format, text, ...)
        if ok then return formatted end
    end
    return text
end

local function tabletStarted()
    return Config.Tablet.Enabled and GetResourceState(Config.Tablet.Resource) == 'started'
end
MJ.tabletStarted = tabletStarted

-- On the tablet while the app is on screen, otherwise a yecoyz_core notification.
function MJ.Notify(text, kind)
    if MJ.tabletVisible and tabletStarted() then
        local ok = pcall(function()
            exports[Config.Tablet.Resource]:Notify({ app = Config.Tablet.AppId, title = MJ.L('title'), text = text })
        end)
        if ok then return end
    end
    Core.Notify(text, kind or 'info', nil, MJ.L('title'))
end

RegisterNetEvent('yecoyz_multijob:client:notify', function(text, kind)
    if type(text) ~= 'string' then return end
    MJ.Notify(text, kind)
end)

---------------------------------------------------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------------------------------------------------
function MJ.Open()
    if MJ.open then return end
    if not OpenClient.CanOpen() then return end
    MJ.open = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open' })
    pcall(OpenClient.OnOpen)
end

function MJ.Close()
    if not MJ.open then return end
    MJ.open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    pcall(OpenClient.OnClose)
end

if Config.Command.Enabled then
    RegisterCommand(Config.Command.Name, function() MJ.Open() end, false)
    if type(Config.Command.Key) == 'string' and Config.Command.Key ~= '' then
        RegisterKeyMapping(Config.Command.Name, MJ.L('keybind'), 'keyboard', Config.Command.Key)
    end
end

RegisterNetEvent('yecoyz_multijob:client:open', function() MJ.Open() end)

-- Something changed on the server (a switch, a hire, a fire, a duty change): the open menu and the app load again.
RegisterNetEvent('yecoyz_multijob:client:changed', function()
    if MJ.open then SendNUIMessage({ action = 'refresh' }) end
    if tabletStarted() then
        pcall(function() exports[Config.Tablet.Resource]:SendAppMessage(Config.Tablet.AppId, 'refresh', {}) end)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == RES and MJ.open then SetNuiFocus(false, false) end
end)

exports('OpenMenu', MJ.Open)
exports('CloseMenu', MJ.Close)
exports('IsOpen', function() return MJ.open end)
