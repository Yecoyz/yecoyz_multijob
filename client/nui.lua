-- The bridge between the page (standalone menu and tablet app) and the server. The page can only reach the server
-- callbacks on these lists; the server checks everything again.
local RES = GetCurrentResourceName()

local PLAYER_CALLS = { get = true, switch = true, offWork = true, duty = true, quit = true, take = true }
local ADMIN_CALLS = { players = true, jobs = true, lookup = true, add = true, remove = true, setGrade = true, switch = true }
local MAX_ARGS = 4

RegisterNUICallback('getLocale', function(_, cb) cb(MJ.locale) end)

RegisterNUICallback('close', function(_, cb)
    cb({})
    MJ.Close()
end)

-- data = { name = 'switch' or 'admin:lookup', args = { ... } }
RegisterNUICallback('call', function(data, cb)
    if type(data) ~= 'table' or type(data.name) ~= 'string' then return cb({ ok = false }) end
    local admin = data.name:match('^admin:(%w+)$')
    if admin then
        if not ADMIN_CALLS[admin] then return cb({ ok = false }) end
    elseif not PLAYER_CALLS[data.name] then
        return cb({ ok = false })
    end

    local args = type(data.args) == 'table' and data.args or {}
    local count = math.min(#args, MAX_ARGS)
    local result = Core.Callback.Await(RES .. ':' .. data.name, table.unpack(args, 1, count))
    cb(result or { ok = false, error = MJ.L('err_timeout') })
end)

---------------------------------------------------------------------------------------------------------------------
-- Links to the other yecoyz apps: on the tablet they open the app there, otherwise their own menu.
---------------------------------------------------------------------------------------------------------------------
local function tabletHasApp(id)
    if not MJ.tabletStarted() then return false end
    local ok, apps = pcall(function() return exports[Config.Tablet.Resource]:GetApps() end)
    if not ok or type(apps) ~= 'table' then return false end
    for _, app in ipairs(apps) do
        if app == id or (type(app) == 'table' and app.id == id) then return true end
    end
    return false
end

RegisterNUICallback('links', function(data, cb)
    local tablet = type(data) == 'table' and data.tablet == true
    local dutyRunning = GetResourceState(Config.Duty.Resource) == 'started'
    cb({
        shifts = dutyRunning and (not tablet or tabletHasApp(Config.Duty.TabletApp)),
    })
end)

RegisterNUICallback('openBossMenu', function(data, cb)
    cb({})
    if type(data) == 'table' and data.tablet and tabletHasApp(Config.BossMenu.TabletApp) then
        pcall(function() exports[Config.Tablet.Resource]:OpenApp(Config.BossMenu.TabletApp) end)
        return
    end
    MJ.Close()
    Core.Callback.Await(RES .. ':bossMenu')
end)

RegisterNUICallback('openShifts', function(data, cb)
    cb({})
    if type(data) == 'table' and data.tablet and tabletHasApp(Config.Duty.TabletApp) then
        pcall(function() exports[Config.Tablet.Resource]:OpenApp(Config.Duty.TabletApp) end)
        return
    end
    MJ.Close()
    ExecuteCommand(Config.Duty.Command)
end)
