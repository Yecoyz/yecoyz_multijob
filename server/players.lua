-- Online players: the jobs they keep, the job they work now, and keeping that in step with the framework.
--
-- The framework job is always the job the player works now. The list here holds every job they keep, the current one
-- included. When the framework job changes and this resource didn't do it (a boss menu hires or fires, an admin uses
-- /setjob), the change is read like this:
--   same job, other grade   -> the stored grade follows (promotions and demotions)
--   to the default job      -> a fire: the old job leaves the list (Config.RemoveOnFire)
--   to another job          -> a hire: the new job is added, the old one stays (Config.KeepOldJob)
-- Changes made while the player was offline are found on the next login by comparing the framework job with the
-- job they worked when they left.
Players = {}

local players = {} -- [source] = { identifier, jobs = { [job] = { grade, added_at, last_active } }, active, grade, lastSwitch, expect }
local EXPECT_MS = 5000

---@return table?
function Players.Get(source)
    return players[source]
end

-- Job names the player keeps, oldest first.
---@return string[]
function Players.Held(p)
    local list = {}
    for job in pairs(p.jobs) do list[#list + 1] = job end
    table.sort(list, function(a, b)
        local ja, jb = p.jobs[a], p.jobs[b]
        if ja.added_at ~= jb.added_at then return ja.added_at < jb.added_at end
        return a < b
    end)
    return list
end

-- Tells the player's open menu (and tablet app) to load again.
function Players.Changed(source)
    TriggerClientEvent('yecoyz_multijob:client:changed', source)
end

-- The next framework job change to `job` is this resource's own (a switch, quit or off work), not an outside one.
function Players.Expect(p, job, grade)
    p.expect = { job = job, grade = grade, untilTime = GetGameTimer() + EXPECT_MS }
end

local function removeFromList(p, job, why)
    if not p.jobs[job] then return end
    DB.RemoveJob(p.identifier, job)
    p.jobs[job] = nil
    Qbox.Pull(p.identifier, job, p)
    TriggerEvent('yecoyz_multijob:server:jobRemoved', p.identifier, job, p.source, why)
    DebugLog('%s lost %s (%s)', p.identifier, job, why)
end
Players.RemoveFromList = removeFromList

-- A message for something found at login (a job lost while offline). The player's screen isn't ready the moment the
-- framework loads them, so it is sent a little later.
local LOGIN_NOTICE_MS = 10000
local function noticeLater(p, key, ...)
    local args = table.pack(...)
    SetTimeout(LOGIN_NOTICE_MS, function()
        local now = players[p.source]
        if now and now.identifier == p.identifier then Notify(p.source, key, 'warning', table.unpack(args, 1, args.n)) end
    end)
end
Players.NoticeLater = noticeLater

local function addToList(p, job, grade)
    local entry = p.jobs[job]
    if entry then
        if entry.grade ~= grade then
            entry.grade = grade
            DB.SaveJob(p.identifier, job, grade)
            Qbox.Push(p.identifier, job, grade, p)
        end
        return
    end
    DB.SaveJob(p.identifier, job, grade)
    p.jobs[job] = { grade = grade, added_at = os.time(), last_active = 0, synced = false }
    Qbox.Push(p.identifier, job, grade, p)
    TriggerEvent('yecoyz_multijob:server:jobAdded', p.identifier, job, grade, p.source)
    DebugLog('%s got %s (grade %d)', p.identifier, job, grade)
end
Players.AddToList = addToList

---------------------------------------------------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------------------------------------------------
function Players.Load(source)
    if not DB.Wait() then return nil end
    local identifier = Core.GetIdentifier(source)
    local job = Core.GetJob(source)
    if not identifier or not job then return nil end

    local p = { source = source, identifier = identifier, jobs = {}, active = job.name, grade = job.grade, lastSwitch = 0 }
    for _, row in ipairs(DB.GetJobs(identifier)) do
        p.jobs[row.job] = { grade = row.grade, added_at = row.added_at, last_active = row.last_active, synced = row.synced }
    end

    -- Changed while offline: the job they worked when they left is not the framework job anymore.
    local meta = DB.GetPlayer(identifier)
    local last = meta and meta.active_job
    if meta then p.lastSwitch = meta.last_switch end
    if last and last ~= job.name and p.jobs[last] then
        if job.name == DefaultJob then
            -- On Qbox a job still in qbx_core's list was not fired (only made not their job): Qbox.OnLoad keeps it.
            if Config.RemoveOnFire and not Qbox.Lists(identifier, last) then
                removeFromList(p, last, 'fired')
                Log(source, 'fired_offline', ('%s was fired from %s while offline'):format(identifier, last), { job = last })
                noticeLater(p, 'fired_offline', JobLabel(last))
            end
        elseif not Config.KeepOldJob then
            removeFromList(p, last, 'replaced')
        end
    end
    if IsTracked(job.name) then addToList(p, job.name, job.grade) end
    if Qbox.enabled then Qbox.OnLoad(p) end

    local first, last_name = Core.GetName(source)
    DB.SavePlayer(identifier, {
        firstname = type(first) == 'string' and first:sub(1, 64) or nil,
        lastname = type(last_name) == 'string' and last_name:sub(1, 64) or nil,
        active_job = job.name,
    })

    players[source] = p
    return p
end

-- The player's state, loaded when needed (a request can come in before the load event did).
function Players.Ensure(source)
    return players[source] or Players.Load(source)
end

function Players.Unload(source)
    players[source] = nil
end

---------------------------------------------------------------------------------------------------------------------
-- Framework job changes
---------------------------------------------------------------------------------------------------------------------
local function onJobUpdated(source, job)
    source = tonumber(source)
    if not source or type(job) ~= 'table' or not job.name then return end
    local p = players[source]
    -- Counted before anything else: server/qbox.lua tells a removal that is part of a job change by it.
    if p then p.jobEvents = (p.jobEvents or 0) + 1 end
    if not p then
        CreateThread(function()
            Players.Load(source)
            Players.Changed(source)
        end)
        return
    end

    -- This resource's own change.
    local expect = p.expect
    if expect and expect.job == job.name and GetGameTimer() < expect.untilTime then
        p.expect = nil
        p.active, p.grade = job.name, job.grade
        Players.Changed(source)
        return
    end

    local change = Rules.ClassifyChange({ name = p.active, grade = p.grade }, job, DefaultJob)
    if change == 'none' then
        Players.Changed(source) -- duty only
        return
    end

    CreateThread(function()
        if change == 'grade' then
            p.grade = job.grade
            if IsTracked(job.name) then addToList(p, job.name, job.grade) end
        else
            local old = p.active
            if change == 'fired' and Config.RemoveOnFire then
                removeFromList(p, old, 'fired')
            elseif change == 'replaced' and not Config.KeepOldJob then
                removeFromList(p, old, 'replaced')
            end
            if IsTracked(job.name) then addToList(p, job.name, job.grade) end
            p.active, p.grade = job.name, job.grade
            DB.SavePlayer(p.identifier, { active_job = job.name })
            -- Qbox: qbx_core's SetJob takes the old job out of its list; when it is still kept here, it goes back.
            if p.jobs[old] then Qbox.Push(p.identifier, old, p.jobs[old].grade, p) end
        end
        Players.Changed(source)
    end)
end

Core.OnJobUpdated(onJobUpdated)

Core.OnPlayerLoaded(function(source)
    CreateThread(function()
        Players.Load(source)
        Players.Changed(source)
    end)
end)

Core.OnPlayerUnloaded(function(source) Players.Unload(source) end)
AddEventHandler('playerDropped', function() Players.Unload(source) end)

-- Players already in when the resource (re)starts.
CreateThread(function()
    if not DB.Wait() then return end
    for _, source in ipairs(Core.GetPlayers() or {}) do
        if not players[source] then Players.Load(source) end
    end
end)
