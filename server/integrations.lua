-- The other yecoyz scripts. Each one is optional: nothing here runs unless that resource is started.
local HOUR_WINDOW = 7 * 86400

local function started(resource)
    return type(resource) == 'string' and GetResourceState(resource) == 'started'
end

---------------------------------------------------------------------------------------------------------------------
-- yecoyz_duty
---------------------------------------------------------------------------------------------------------------------
function DutyRunning()
    return started(Config.Duty.Resource)
end

-- Whether yecoyz_duty tracks this job (its Config.Jobs). Jobs it doesn't track use the framework's duty.
local function dutyTracks(job)
    if not DutyRunning() then return false end
    local ok, tracked = pcall(function() return exports[Config.Duty.Resource]:IsDutyJob(job) end)
    return ok and tracked == true
end

---@return boolean
function GetDuty(source)
    local job = Core.GetJob(source)
    if not job then return false end
    if dutyTracks(job.name) then
        local ok, state = pcall(function() return exports[Config.Duty.Resource]:GetDutyState(source) end)
        if ok and state ~= nil then return state == true end
    end
    return job.onDuty == true
end

-- Duty of the job the player works now.
---@return boolean ok
function SetDuty(source, onDuty)
    local job = Core.GetJob(source)
    if not job or job.name == DefaultJob then return false end
    onDuty = onDuty == true
    if dutyTracks(job.name) then
        -- yecoyz_duty's SetDuty returns the new state, not success.
        pcall(function() return exports[Config.Duty.Resource]:SetDuty(source, onDuty) end)
        RefreshOtherApp(source, Config.Duty.Resource)
    else
        pcall(Core.SetDuty, source, onDuty)
    end
    return GetDuty(source) == onDuty
end

-- Online players with the job, and how many of them are on duty.
---@return integer online
---@return integer onDuty
function JobHeadcount(job)
    local list = Core.GetPlayersByJob(job) or {}
    local duty = 0
    for i = 1, #list do
        if GetDuty(list[i]) then duty = duty + 1 end
    end
    return #list, duty
end

-- Seconds worked per job in the last 7 days, from yecoyz_duty's shift history. {} when it isn't running.
---@return table<string, integer>
function WeekHours(identifier)
    local hours = {}
    if not Config.Duty.ShowHours or not DutyRunning() then return hours end
    local ok, raw = pcall(MySQL.scalar.await, 'SELECT `history` FROM `yecoyz_duty` WHERE `identifier` = ? LIMIT 1', { identifier })
    if not ok or type(raw) ~= 'string' then return hours end
    local decoded, history = pcall(json.decode, raw)
    if not decoded or type(history) ~= 'table' then return hours end
    local since = os.time() - HOUR_WINDOW
    for _, shift in ipairs(history) do
        local start = tonumber(shift.startTime)
        if shift.job and start and start >= since then
            hours[shift.job] = (hours[shift.job] or 0) + (tonumber(shift.duration) or 0)
        end
    end
    return hours
end

---------------------------------------------------------------------------------------------------------------------
-- yecoyz_bossmenu
---------------------------------------------------------------------------------------------------------------------
function BossMenuRunning()
    return Config.BossMenu.Button and started(Config.BossMenu.Resource)
end

-- Whether the player can open the boss menu for the job they work now.
function HasBossMenu(source)
    if not BossMenuRunning() then return false end
    local ok, access = pcall(function() return exports[Config.BossMenu.Resource]:GetAccess(source) end)
    return ok and access ~= nil
end

function OpenBossMenu(source)
    if not HasBossMenu(source) then return false end
    local ok, opened = pcall(function() return exports[Config.BossMenu.Resource]:OpenBossMenu(source) end)
    return ok and opened == true
end

---------------------------------------------------------------------------------------------------------------------
-- yecoyz_tablet
---------------------------------------------------------------------------------------------------------------------
function TabletRunning()
    return Config.Tablet.Enabled and started(Config.Tablet.Resource)
end

-- Tells another resource's tablet app (yecoyz_duty) to load again after a change made here.
function RefreshOtherApp(source, appId)
    if not TabletRunning() then return end
    pcall(function() exports[Config.Tablet.Resource]:SendAppMessage(source, appId, 'refresh', {}) end)
end
