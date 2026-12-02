-- Admin: see and change any online player's jobs, from the menu's Admin page or with commands.
-- Admins skip the job limit and the exclusive groups (they are for fixing things).
local RES = GetCurrentResourceName()

local function onlineTarget(value)
    local target = tonumber(value)
    if not target or math.type(target) ~= 'integer' then return nil end
    if not Core.GetIdentifier(target) then return nil end
    return target
end

-- Every job of the framework with its grades, for the admin's pickers.
local function allJobs()
    local list = {}
    local ok, jobs = pcall(Core.GetJobs)
    if not ok or type(jobs) ~= 'table' then return list end
    for name, data in pairs(jobs) do
        if IsTracked(name) then
            local grades = {}
            for key, g in pairs(data.grades or {}) do
                local grade = tonumber(g.grade) or tonumber(key)
                if grade then grades[#grades + 1] = { grade = grade, label = g.label or g.name or tostring(grade) } end
            end
            table.sort(grades, function(a, b) return a.grade < b.grade end)
            list[#list + 1] = { job = name, label = data.label or name, grades = grades }
        end
    end
    table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)
    return list
end

local function lookup(target)
    local p = Players.Ensure(target)
    if not p then return nil end
    local jobs = {}
    for _, job in ipairs(Players.Held(p)) do
        local grade = p.jobs[job].grade
        local g = GradeData(job, grade)
        jobs[#jobs + 1] = { job = job, label = JobLabel(job), grade = grade, gradeLabel = g and g.label or tostring(grade), active = p.active == job }
    end
    return {
        source = target,
        name = Core.GetFullName(target) or GetPlayerName(target),
        identifier = p.identifier,
        active = p.active,
        activeLabel = JobLabel(p.active),
        jobs = jobs,
        max = Config.MaxJobs,
    }
end

local function adminCallback(name, fn)
    Core.Callback.Register(RES .. ':admin:' .. name, function(source, ...)
        if not Config.Admin.Page or not IsAdmin(source) then
            Log(source, 'admin_denied', ('%s tried admin:%s without permission'):format(GetPlayerName(source) or source, name))
            return { ok = false, error = L('err_no_permission') }
        end
        local ok, result = pcall(fn, source, ...)
        if not ok then
            print(('^1[yecoyz_multijob] admin:%s: %s^7'):format(name, tostring(result)))
            return { ok = false, error = L('err_failed') }
        end
        return result
    end)
end

local function adminResult(target, ok, reason)
    return { ok = ok == true, error = not ok and L('err_' .. tostring(reason or 'failed'), '') or nil, data = lookup(target) }
end

adminCallback('players', function()
    local list = {}
    for _, src in ipairs(Core.GetPlayers() or {}) do
        local job = Core.GetJob(src)
        list[#list + 1] = { source = src, name = Core.GetFullName(src) or GetPlayerName(src), job = job and job.label or '' }
    end
    table.sort(list, function(a, b) return a.source < b.source end)
    return { ok = true, data = list }
end)

adminCallback('jobs', function()
    return { ok = true, data = allJobs() }
end)

adminCallback('lookup', function(_, target)
    target = onlineTarget(target)
    if not target then return { ok = false, error = L('err_no_player') } end
    return { ok = true, data = lookup(target) }
end)

local function adminChange(source, target, action, job, detail)
    Log(source, 'admin_' .. action, ('%s %s %s for %s'):format(Core.GetFullName(source) or source, action, job, Core.GetFullName(target) or target), { job = job, target = target, detail = detail })
    if target ~= source then Notify(target, 'admin_' .. action, 'info', JobLabel(job)) end
end

adminCallback('add', function(source, target, job, grade)
    target, job, grade = onlineTarget(target), CleanName(job), tonumber(grade)
    if not target or not job or not grade then return { ok = false, error = L('err_invalid') } end
    local ok, reason = Actions.Add(target, job, math.floor(grade), { force = true })
    if ok then adminChange(source, target, 'added', job, grade) end
    return adminResult(target, ok, reason)
end)

adminCallback('remove', function(source, target, job)
    target, job = onlineTarget(target), CleanName(job)
    if not target or not job then return { ok = false, error = L('err_invalid') } end
    local ok, reason = Actions.Remove(target, job, 'admin')
    if ok then adminChange(source, target, 'removed', job) end
    return adminResult(target, ok, reason)
end)

adminCallback('setGrade', function(source, target, job, grade)
    target, job, grade = onlineTarget(target), CleanName(job), tonumber(grade)
    if not target or not job or not grade then return { ok = false, error = L('err_invalid') } end
    local ok, reason = Actions.SetGrade(target, job, math.floor(grade))
    if ok then adminChange(source, target, 'grade', job, grade) end
    return adminResult(target, ok, reason)
end)

adminCallback('switch', function(source, target, job)
    target, job = onlineTarget(target), CleanName(job)
    if not target or not job then return { ok = false, error = L('err_invalid') } end
    local ok, reason = Actions.Switch(target, job, { force = true })
    if ok then adminChange(source, target, 'switched', job) end
    return adminResult(target, ok, reason)
end)

---------------------------------------------------------------------------------------------------------------------
-- Commands: /addjob [id] [job] [grade], /removejob [id] [job], /checkjobs [id]. The server console may use them too.
---------------------------------------------------------------------------------------------------------------------
if not Config.Admin.Commands then return end

local function reply(source, text, kind)
    if source == 0 then print('[yecoyz_multijob] ' .. text) else NotifyText(source, text, kind) end
end

-- Qbox has /addjob and /removejob of its own (qbx_core). Those change Qbox's job list, which this resource follows
-- (server/qbox.lua), so only /checkjobs is added there.
local QBOX_HAS = { addjob = true, removejob = true }

local function command(name, fn)
    if Qbox.enabled and QBOX_HAS[name] then return end
    RegisterCommand(name, function(source, args)
        if source ~= 0 and not IsAdmin(source) then return reply(source, L('err_no_permission'), 'error') end
        CreateThread(function() fn(source, args) end)
    end, false)
end

command('addjob', function(source, args)
    local target, job, grade = onlineTarget(args[1]), CleanName(args[2]), tonumber(args[3] or 0)
    if not target or not job or not grade then return reply(source, L('cmd_addjob_usage'), 'error') end
    local ok, reason = Actions.Add(target, job, math.floor(grade), { force = true })
    if not ok then return reply(source, L('err_' .. tostring(reason), ''), 'error') end
    if source ~= 0 then adminChange(source, target, 'added', job, grade) end
    reply(source, L('cmd_added', JobLabel(job), Core.GetFullName(target) or target), 'success')
end)

command('removejob', function(source, args)
    local target, job = onlineTarget(args[1]), CleanName(args[2])
    if not target or not job then return reply(source, L('cmd_removejob_usage'), 'error') end
    local ok, reason = Actions.Remove(target, job, 'admin')
    if not ok then return reply(source, L('err_' .. tostring(reason), ''), 'error') end
    if source ~= 0 then adminChange(source, target, 'removed', job) end
    reply(source, L('cmd_removed', JobLabel(job), Core.GetFullName(target) or target), 'success')
end)

command('checkjobs', function(source, args)
    local target = onlineTarget(args[1])
    if not target then return reply(source, L('cmd_checkjobs_usage'), 'error') end
    local data = lookup(target)
    if not data then return reply(source, L('err_no_player'), 'error') end
    local parts = {}
    for _, j in ipairs(data.jobs) do
        parts[#parts + 1] = ('%s (%s)%s'):format(j.label, j.gradeLabel, j.active and ' *' or '')
    end
    reply(source, L('cmd_checkjobs', data.name, #parts > 0 and table.concat(parts, ', ') or L('none')), 'info')
end)
