-- What the menu asks the server for. The client only says what the player wants; everything is checked here.
local RES = GetCurrentResourceName()
local ACTION_GAP_MS = 600

local busy, lastAction = {}, {}

AddEventHandler('playerDropped', function()
    busy[source] = nil
    lastAction[source] = nil
end)

-- One change at a time per player, with a short gap between changes.
local function guarded(fn)
    return function(source, ...)
        local now = GetGameTimer()
        if busy[source] or (lastAction[source] and now - lastAction[source] < ACTION_GAP_MS) then
            return { ok = false, error = L('err_busy') }
        end
        busy[source] = true
        lastAction[source] = now
        local ok, result = pcall(fn, source, ...)
        busy[source] = nil
        if not ok then
            print(('^1[yecoyz_multijob] %s^7'):format(tostring(result)))
            return { ok = false, error = L('err_failed') }
        end
        return result
    end
end

-- { ok = true, data = overview } or { ok = false, error = text }
local function answer(source, ok, reason, message, extra)
    local result = { ok = ok == true, data = Overview(source) }
    if not ok then
        result.error = message or L('err_' .. tostring(reason or 'failed'), extra and JobLabel(extra) or '')
    end
    return result
end
Answer = answer

---------------------------------------------------------------------------------------------------------------------
-- The overview: everything the menu shows.
---------------------------------------------------------------------------------------------------------------------
local function jobEntry(p, job, grade, hours)
    local data = JobData(job)
    local g = data and GradeData(job, grade)
    local online, onDuty = 0, 0
    if data then online, onDuty = JobHeadcount(job) end
    local entry = p.jobs[job]
    return {
        job = job,
        label = data and data.label or job,
        icon = JobIcon(job),
        grade = grade,
        gradeLabel = g and g.label or tostring(grade),
        salary = g and g.salary or 0,
        isBoss = g and g.isBoss == true or false,
        active = p.active == job,
        missing = data == nil,
        kept = entry ~= nil,
        online = online,
        onDuty = onDuty,
        hours = hours[job] or 0,
        lastActive = entry and entry.last_active or 0,
    }
end

function Overview(source)
    local p = Players.Ensure(source)
    if not p then return nil end
    local hours = WeekHours(p.identifier)
    local held = Players.Held(p)
    local jobs = {}
    for i = 1, #held do jobs[#jobs + 1] = jobEntry(p, held[i], p.jobs[held[i]].grade, hours) end
    -- A job this resource doesn't keep (Config.Ignore) can still be the one they work now.
    if p.active ~= DefaultJob and not p.jobs[p.active] then jobs[#jobs + 1] = jobEntry(p, p.active, p.grade, hours) end

    local unlimited = HasUnlimited(source)
    local rules = { max = Config.MaxJobs, unlimited = unlimited, defaultJob = DefaultJob, ignore = Config.Ignore, exclusive = Config.Exclusive }

    local center = {}
    if Config.JobCenter.Enabled then
        for _, e in ipairs(Config.JobCenter.Jobs) do
            local data = JobData(e.job)
            if data then
                local g = GradeData(e.job, e.grade or 0)
                local ok, reason, other = Rules.CanAdd(rules, held, e.job)
                center[#center + 1] = {
                    job = e.job,
                    label = data.label,
                    icon = e.icon or JobIcon(e.job),
                    text = e.text or '',
                    gradeLabel = g and g.label or '',
                    salary = g and g.salary or 0,
                    held = p.jobs[e.job] ~= nil or p.active == e.job,
                    blocked = (not ok and reason ~= 'held') and L('err_' .. reason, other and JobLabel(other) or '') or nil,
                }
            end
        end
    end

    return {
        me = {
            name = Core.GetFullName(source) or GetPlayerName(source),
            active = p.active,
            activeLabel = JobLabel(p.active),
            onDuty = p.active ~= DefaultJob and GetDuty(source) or false,
            usesDuty = p.active ~= DefaultJob,
        },
        jobs = jobs,
        limits = { used = #held, max = Config.MaxJobs, unlimited = unlimited },
        cooldown = Rules.CooldownLeft(p.lastSwitch, os.time(), Config.Switch.Cooldown),
        defaultJob = { job = DefaultJob, label = JobLabel(DefaultJob) },
        features = {
            quit = Config.Quit.Enabled,
            offWork = Config.OffWork,
            jobCenter = Config.JobCenter.Enabled and #center > 0,
            bossMenu = HasBossMenu(source),
            hours = Config.Duty.ShowHours and DutyRunning(),
            admin = Config.Admin.Page and IsAdmin(source),
        },
        center = center,
    }
end

---------------------------------------------------------------------------------------------------------------------
-- Player callbacks
---------------------------------------------------------------------------------------------------------------------
Core.Callback.Register(RES .. ':get', function(source)
    return { ok = true, data = Overview(source) }
end)

Core.Callback.Register(RES .. ':switch', guarded(function(source, job)
    job = CleanName(job)
    if not job then return answer(source, false, 'invalid') end
    local ok, reason, message = Actions.Switch(source, job)
    if ok then Notify(source, 'switched', 'success', JobLabel(job)) end
    return answer(source, ok, reason, message)
end))

Core.Callback.Register(RES .. ':offWork', guarded(function(source)
    if not Config.OffWork then return answer(source, false, 'disabled') end
    local ok, reason, message = Actions.Switch(source, DefaultJob)
    if ok then Notify(source, 'off_work', 'info') end
    return answer(source, ok, reason, message)
end))

Core.Callback.Register(RES .. ':duty', guarded(function(source, onDuty)
    if type(onDuty) ~= 'boolean' then return answer(source, false, 'invalid') end
    local p = Players.Ensure(source)
    if not p or p.active == DefaultJob then return answer(source, false, 'no_job_now') end
    local ok = SetDuty(source, onDuty)
    if ok then Notify(source, onDuty and 'duty_on' or 'duty_off', onDuty and 'success' or 'info', JobLabel(p.active)) end
    return answer(source, ok, 'failed')
end))

Core.Callback.Register(RES .. ':quit', guarded(function(source, job)
    job = CleanName(job)
    if not job then return answer(source, false, 'invalid') end
    local ok, reason = Actions.Quit(source, job)
    if ok then Notify(source, 'quit_done', 'info', JobLabel(job)) end
    return answer(source, ok, reason)
end))

Core.Callback.Register(RES .. ':take', guarded(function(source, job)
    job = CleanName(job)
    if not job then return answer(source, false, 'invalid') end
    local ok, reason, message = Actions.TakeCenterJob(source, job)
    if ok then Notify(source, 'taken', 'success', JobLabel(job)) end
    return answer(source, ok, reason, message, job)
end))

Core.Callback.Register(RES .. ':bossMenu', function(source)
    return { ok = OpenBossMenu(source) }
end)
