-- What players, admins and other scripts can do: add, remove, switch, quit, change grades.
-- Every function returns true, or false and a reason (a locale key without the 'err_' prefix).
Actions = {}

local function rulesFor(source)
    return {
        max = Config.MaxJobs,
        unlimited = HasUnlimited(source),
        defaultJob = DefaultJob,
        ignore = Config.Ignore,
        exclusive = Config.Exclusive,
    }
end

-- An online player's state from a server id, or an offline character's identifier.
-- Returns p (online, may be nil), identifier.
local function resolve(target)
    if type(target) == 'number' then
        local p = Players.Ensure(target)
        return p, p and p.identifier
    end
    if type(target) == 'string' and target ~= '' then
        local source = Core.GetSourceFromIdentifier(target)
        if source then return Players.Ensure(source), target end
        return nil, target
    end
    return nil, nil
end
Actions.Resolve = resolve

local function heldOffline(identifier)
    local list = {}
    for _, row in ipairs(DB.GetJobs(identifier)) do list[#list + 1] = row.job end
    return list
end

-- A grade that exists in the job (the wanted one, or the closest below it).
local function validGrade(job, grade)
    local data = JobData(job)
    if not data then return nil, 'no_job' end
    local resolved = Rules.ResolveGrade(data.grades or {}, tonumber(grade) or 0)
    if not resolved then return nil, 'no_job' end
    return resolved
end

-- The framework job of a character. On Qbox only the primary job changes (qbx_core's SetJob would take the old job
-- out of its job list, see server/qbox.lua).
local function setJob(identifier, source, job, grade)
    if Qbox.enabled then return Qbox.SetActive(identifier, job, grade) end
    if source then return Core.SetJob(source, job, grade) end
    return Core.SetJobByIdentifier(identifier, job, grade)
end

-- Sets the framework job of an online player as this resource's own change.
local function setFrameworkJob(p, job, grade)
    Players.Expect(p, job, grade)
    if not setJob(p.identifier, p.source, job, grade) then
        p.expect = nil
        return false
    end
    p.active, p.grade = job, grade
    return true
end

---------------------------------------------------------------------------------------------------------------------
-- Adding and removing
---------------------------------------------------------------------------------------------------------------------
---@param target integer|string server id or identifier
---@param job string
---@return boolean ok
---@return string? reason
---@return string? other
function Actions.CanAdd(target, job)
    local p, identifier = resolve(target)
    if not identifier then return false, 'no_player' end
    if not JobData(job) then return false, 'no_job' end
    local held = p and Players.Held(p) or heldOffline(identifier)
    return Rules.CanAdd(rulesFor(p and p.source), held, job)
end

-- Adds a job to the list (the player keeps working their current job). opts.force skips the limit and groups.
---@return boolean ok
---@return string? reason
function Actions.Add(target, job, grade, opts)
    opts = opts or {}
    local p, identifier = resolve(target)
    if not identifier then return false, 'no_player' end
    local resolved, err = validGrade(job, grade)
    if not resolved then return false, err end
    if not IsTracked(job) then return false, 'ignored' end

    local held = p and Players.Held(p) or heldOffline(identifier)
    local isHeld = false
    for i = 1, #held do if held[i] == job then isHeld = true end end
    if isHeld then return Actions.SetGrade(target, job, resolved) end

    if not opts.force then
        local ok, reason = Rules.CanAdd(rulesFor(p and p.source), held, job)
        if not ok then return false, reason end
    end

    if p then
        Players.AddToList(p, job, resolved)
        Players.Changed(p.source)
    else
        DB.SaveJob(identifier, job, resolved)
        Qbox.Push(identifier, job, resolved)
        TriggerEvent('yecoyz_multijob:server:jobAdded', identifier, job, resolved, nil)
    end
    return true
end

-- Takes a job away. When it is the job they work now, they become unemployed.
---@return boolean ok
---@return string? reason
function Actions.Remove(target, job, why)
    local p, identifier = resolve(target)
    if not identifier then return false, 'no_player' end

    if p then
        local wasActive = p.active == job
        if not wasActive and not p.jobs[job] then return false, 'not_held' end
        if wasActive then
            if not setFrameworkJob(p, DefaultJob, 0) then return false, 'failed' end
            DB.SavePlayer(p.identifier, { active_job = DefaultJob })
        end
        Players.RemoveFromList(p, job, why or 'removed')
        Players.Changed(p.source)
        return true
    end

    local meta = DB.GetPlayer(identifier)
    if meta and meta.active_job == job then
        if not setJob(identifier, nil, DefaultJob, 0) then return false, 'failed' end
        DB.SavePlayer(identifier, { active_job = DefaultJob })
    end
    if not DB.RemoveJob(identifier, job) then return false, 'not_held' end
    Qbox.Pull(identifier, job)
    TriggerEvent('yecoyz_multijob:server:jobRemoved', identifier, job, nil, why or 'removed')
    return true
end

-- Changes the grade a player keeps for a job (and their framework grade when they work it now).
---@return boolean ok
---@return string? reason
function Actions.SetGrade(target, job, grade)
    local p, identifier = resolve(target)
    if not identifier then return false, 'no_player' end
    local resolved, err = validGrade(job, grade)
    if not resolved then return false, err end
    if resolved ~= tonumber(grade) then return false, 'no_grade' end

    if p then
        if not p.jobs[job] and p.active ~= job then return false, 'not_held' end
        if p.active == job and p.grade ~= resolved and not setFrameworkJob(p, job, resolved) then return false, 'failed' end
        if IsTracked(job) then Players.AddToList(p, job, resolved) end
        Players.Changed(p.source)
        return true
    end

    local meta = DB.GetPlayer(identifier)
    local heldRow = false
    for _, row in ipairs(DB.GetJobs(identifier)) do if row.job == job then heldRow = true end end
    if not heldRow and not (meta and meta.active_job == job) then return false, 'not_held' end
    if meta and meta.active_job == job and not setJob(identifier, nil, job, resolved) then return false, 'failed' end
    if heldRow then
        DB.SaveJob(identifier, job, resolved)
        Qbox.Push(identifier, job, resolved)
    end
    return true
end

---------------------------------------------------------------------------------------------------------------------
-- Switching
---------------------------------------------------------------------------------------------------------------------
local function blockedReason(source)
    local ped = GetPlayerPed(source)
    if ped == 0 then return nil end
    if Config.Switch.BlockWhenDead and GetEntityHealth(ped) <= 0 then return 'dead' end
    if Config.Switch.BlockInVehicle and GetVehiclePedIsIn(ped, false) ~= 0 then return 'in_vehicle' end
    return nil
end

local function applyDuty(source, wasOnDuty)
    local mode = Config.Switch.Duty
    local want = mode == 'on' or (mode == 'keep' and wasOnDuty)
    if GetDuty(source) ~= want then SetDuty(source, want) end
end

-- Starts working another kept job (or the default job). opts.force skips the cooldown and the checks.
---@return boolean ok
---@return string? reason
---@return string? message a message from OpenServer.CanSwitch
function Actions.Switch(source, job, opts)
    opts = opts or {}
    local p = Players.Ensure(source)
    if not p then return false, 'no_player' end
    if p.active == job then return true end
    if job ~= DefaultJob and not p.jobs[job] then return false, 'not_held' end

    local now = os.time()
    if not opts.force then
        local left = Rules.CooldownLeft(p.lastSwitch, now, Config.Switch.Cooldown)
        if left > 0 then return false, 'cooldown' end
        local blocked = blockedReason(source)
        if blocked then return false, blocked end
        local ok, allowed, message = pcall(OpenServer.CanSwitch, source, p.active, job)
        if ok and allowed == false then return false, 'blocked', type(message) == 'string' and message or nil end
    end

    local grade = 0
    if job ~= DefaultJob then
        local resolved, err = validGrade(job, p.jobs[job].grade)
        if not resolved then return false, err end
        grade = resolved
    end

    local from = p.active
    local wasOnDuty = GetDuty(source)
    -- Close the shift in the old job first, so its hours are saved to that job.
    if wasOnDuty and from ~= DefaultJob then SetDuty(source, false) end

    if not setFrameworkJob(p, job, grade) then return false, 'failed' end
    if job ~= DefaultJob then
        if p.jobs[job].grade ~= grade then Players.AddToList(p, job, grade) end
        p.jobs[job].last_active = now
        DB.TouchJob(p.identifier, job)
        applyDuty(source, wasOnDuty)
    end

    p.lastSwitch = now
    DB.SavePlayer(p.identifier, { active_job = job, last_switch = now })
    TriggerEvent('yecoyz_multijob:server:jobSwitched', source, from, job)
    pcall(OpenServer.OnSwitched, source, from, job)
    Log(source, 'switch', ('%s switched from %s to %s'):format(Core.GetFullName(source) or source, from, job), { from = from, to = job })
    Players.Changed(source)
    return true
end

-- Quits a job from the menu. Online bosses of the job get a message.
function Actions.Quit(source, job)
    if not Config.Quit.Enabled then return false, 'disabled' end
    local p = Players.Ensure(source)
    if not p or not p.jobs[job] then return false, 'not_held' end
    local wasActive = p.active == job
    if wasActive and GetDuty(source) then SetDuty(source, false) end

    local ok, reason = Actions.Remove(source, job, 'quit')
    if not ok then return false, reason end

    local name = Core.GetFullName(source) or tostring(source)
    Log(source, 'quit', ('%s quit %s'):format(name, job), { job = job })
    if Config.Quit.NotifyBosses then
        for _, other in ipairs(Core.GetPlayersByJob(job) or {}) do
            local otherJob = Core.GetJob(other)
            if other ~= source and otherJob and otherJob.isBoss then Notify(other, 'boss_quit', 'warning', name, JobLabel(job)) end
        end
    end
    return true
end

-- Takes a job from Find work (Config.JobCenter).
function Actions.TakeCenterJob(source, job)
    local center = Config.JobCenter
    if not center.Enabled then return false, 'disabled' end
    local entry
    for _, e in ipairs(center.Jobs) do if e.job == job then entry = e end end
    if not entry then return false, 'no_job' end

    local ok, allowed, message = pcall(OpenServer.CanTakeJob, source, job)
    if ok and allowed == false then return false, 'blocked', type(message) == 'string' and message or nil end

    local added, reason = Actions.Add(source, job, entry.grade or 0)
    if not added then return false, reason end
    Log(source, 'take', ('%s took %s from Find work'):format(Core.GetFullName(source) or source, job), { job = job })
    if center.SwitchOnTake then Actions.Switch(source, job, { force = true }) end
    return true
end

-- Every stored grade of a job moves along when a boss menu renumbers its ranks ({ [old] = new }).
---@return integer changed rows
function Actions.RemapGrades(job, map)
    if type(job) ~= 'string' or type(map) ~= 'table' then return 0 end
    ForgetJobData(job)
    -- Online players working the job now are left out: their grade follows the framework job by itself (the boss menu
    -- moves it), and moving it here too would move it twice.
    local skip, online = {}, {}
    for _, source in ipairs(Core.GetPlayers() or {}) do
        local p = Players.Get(source)
        if p and p.jobs[job] then
            if p.active == job then skip[#skip + 1] = p.identifier else online[#online + 1] = p end
        end
    end

    local grades, seen = {}, {}
    local members = DB.GetMembers(job)
    for _, row in ipairs(members) do
        if not seen[row.grade] then seen[row.grade] = true; grades[#grades + 1] = row.grade end
    end
    local changes = Rules.RemapGrades(map, grades)
    local count = DB.RemapGrades(job, changes, skip)
    if count == 0 then return 0 end

    local moved = {}
    for i = 1, #changes do moved[changes[i].from] = changes[i].to end
    if Qbox.enabled then
        local skipped = {}
        for i = 1, #skip do skipped[skip[i]] = true end
        for _, row in ipairs(members) do
            if moved[row.grade] and not skipped[row.identifier] then Qbox.Push(row.identifier, job, moved[row.grade]) end
        end
    end
    for i = 1, #online do
        local entry = online[i].jobs[job]
        if moved[entry.grade] then
            entry.grade = moved[entry.grade]
            Players.Changed(online[i].source)
        end
    end
    return count
end
