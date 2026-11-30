-- Exports for other scripts (boss menus, job centres, admin tools). A `target` is an online player's server id or a
-- character identifier (online or offline). Functions that change something return true, or false and a reason:
-- 'no_player', 'no_job', 'no_grade', 'not_held', 'ignored', 'held', 'full', 'exclusive', 'cooldown', 'dead',
-- 'in_vehicle', 'blocked', 'failed'.
--
-- Server events (AddEventHandler):
--   yecoyz_multijob:server:jobAdded    (identifier, job, grade, source?)
--   yecoyz_multijob:server:jobRemoved  (identifier, job, source?, why)  why: 'fired' | 'quit' | 'admin' | 'removed' | 'replaced'
--   yecoyz_multijob:server:jobSwitched (source, fromJob, toJob)

local function jobsOf(target)
    local p, identifier = Actions.Resolve(target)
    local list = {}
    if p then
        for _, job in ipairs(Players.Held(p)) do list[#list + 1] = { job = job, grade = p.jobs[job].grade, active = p.active == job } end
        return list
    end
    if not identifier then return list end
    local meta = DB.GetPlayer(identifier)
    for _, row in ipairs(DB.GetJobs(identifier)) do
        list[#list + 1] = { job = row.job, grade = row.grade, active = meta ~= nil and meta.active_job == row.job }
    end
    return list
end

--- Every job the player keeps, the current one included.
---@param target integer|string
---@return { job: string, grade: integer, active: boolean }[]
exports('GetJobs', jobsOf)

--- Whether the player keeps the job (working it now or not).
---@param target integer|string
---@param job string
---@param minGrade integer?
---@return boolean
exports('HasJob', function(target, job, minGrade)
    for _, entry in ipairs(jobsOf(target)) do
        if entry.job == job then return entry.grade >= (tonumber(minGrade) or 0) end
    end
    return false
end)

--- Whether the job can be added (limit, Config.Ignore, exclusive groups). Call it before hiring someone.
---@param target integer|string
---@param job string
---@return boolean ok
---@return string? reason
exports('CanAddJob', function(target, job)
    return Actions.CanAdd(target, job)
end)

--- Adds a job to the player's list; they keep working their current job. Respects the limit and groups.
---@param target integer|string
---@param job string
---@param grade integer
---@return boolean ok
---@return string? reason
exports('AddJob', function(target, job, grade)
    return Actions.Add(target, job, grade)
end)

--- Takes a job away. When it is the job they work now, they become unemployed.
---@param target integer|string
---@param job string
---@return boolean ok
---@return string? reason
exports('RemoveJob', function(target, job)
    return Actions.Remove(target, job, 'removed')
end)

--- Changes the grade the player has in a job (works for jobs they don't work right now, and offline players).
---@param target integer|string
---@param job string
---@param grade integer
---@return boolean ok
---@return string? reason
exports('SetJobGrade', function(target, job, grade)
    return Actions.SetGrade(target, job, grade)
end)

--- Switches an online player to a job they keep, without the cooldown and the switch checks.
---@param source integer
---@param job string
---@return boolean ok
---@return string? reason
exports('SwitchJob', function(source, job)
    return Actions.Switch(tonumber(source), job, { force = true })
end)

--- Everyone who keeps the job, online or not, also those working another job right now.
--- { identifier, grade, name, active (works it now), source (when online) }
---@param job string
---@return table[]
exports('GetJobMembers', function(job)
    local list = {}
    if type(job) ~= 'string' then return list end
    for _, row in ipairs(DB.GetMembers(job)) do
        local source = Core.GetSourceFromIdentifier(row.identifier)
        local p = source and Players.Get(source)
        local entry = {
            identifier = row.identifier,
            grade = row.grade,
            name = ((row.firstname or '') .. ' ' .. (row.lastname or '')):gsub('^%s+', ''):gsub('%s+$', ''),
            active = p and p.active == job or (not p and row.active_job == job),
            source = source,
            lastActive = row.last_active,
        }
        if p then
            entry.grade = p.jobs[job] and p.jobs[job].grade or entry.grade
            entry.name = Core.GetFullName(source) or entry.name
        end
        list[#list + 1] = entry
    end
    return list
end)

--- A boss menu renumbered a job's ranks: every kept grade moves along. map = { [oldGrade] = newGrade }.
---@param job string
---@param map table<integer, integer>
---@return integer changed
exports('RemapGrades', function(job, map)
    return Actions.RemapGrades(job, map)
end)

--- How many jobs the player can keep (0 = no limit).
---@param source integer
---@return integer
exports('GetMaxJobs', function(source)
    if HasUnlimited(tonumber(source)) then return 0 end
    return Config.MaxJobs
end)

--- Opens the jobs menu for the player.
---@param source integer
exports('OpenMenu', function(source)
    TriggerClientEvent('yecoyz_multijob:client:open', source)
end)
