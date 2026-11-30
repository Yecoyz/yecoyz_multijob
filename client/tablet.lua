-- The jobs menu as an app on yecoyz_tablet (Config.Tablet). The app is the same page in tablet mode
-- (web/dist/index.html#tablet=<tablet resource>), shown in the tablet's frame. Every player gets it: everyone can
-- keep jobs, and Find work is for players without one.
local TABLET = Config.Tablet
if not TABLET.Enabled then return end

local function registerApp()
    if not MJ.tabletStarted() then return end
    local called, ok, err = pcall(function()
        return exports[TABLET.Resource]:RegisterApp({
            id = TABLET.AppId,
            label = TABLET.Label or MJ.L('title'),
            ui = 'web/dist/index.html#tablet=' .. TABLET.Resource,
            icon = TABLET.Icon,
            color = TABLET.Color,
            description = MJ.L('tablet_description'),
            author = 'Yecoyz',
            installedByDefault = TABLET.InstalledByDefault ~= false,
            removable = TABLET.Removable ~= false,
        })
    end)
    if not called or not ok then
        print(('^3[yecoyz_multijob] could not add the tablet app: %s^7'):format(tostring(called and err or ok)))
    end
end

CreateThread(registerApp)

-- The tablet forgets its apps when it restarts.
AddEventHandler('onClientResourceStart', function(name)
    if name == TABLET.Resource then registerApp() end
end)
AddEventHandler('onClientResourceStop', function(name)
    if name == TABLET.Resource then MJ.tabletVisible = false end
end)

-- Whether the app is on screen decides where messages go (MJ.Notify).
AddEventHandler(TABLET.Resource .. ':client:appOpened', function(id)
    if id == TABLET.AppId then MJ.tabletVisible = true end
end)
AddEventHandler(TABLET.Resource .. ':client:appClosed', function(id)
    if id == TABLET.AppId then MJ.tabletVisible = false end
end)
