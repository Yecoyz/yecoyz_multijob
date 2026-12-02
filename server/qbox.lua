-- Qbox keeps a job list of its own (qbx_core's player_groups: PlayerData.jobs), which qbx_management and other Qbox
-- scripts read and change. On Qbox this file keeps that list and this resource's list the same:
--   - jobs kept here are added to Qbox's list, removed jobs and new grades follow, and a switch only changes the
--     primary job (qbx_core's SetJob would take the old job out of its list);
--   - jobs Qbox adds, removes or promotes (qbx_management, /addjob, /removejob) are read back, online right away and
--     offline on the next login.
-- Qbox's list holds at most qbx:max_jobs_per_player jobs (1 by default). A job that doesn't fit stays kept here, only
-- Qbox doesn't list it; the job a player works always fits, the others are taken out of Qbox's list to make room.
-- Each kept job remembers whether Qbox listed it (`synced`), so a job that is gone from Qbox's list after a login is
-- only read as "removed while offline" when Qbox really had it.
Qbox = { enabled = Core.Framework == 'qbox' }
if not Qbox.enabled then
    function Qbox.Push() return false end
    function Qbox.Pull() end
    function Qbox.Lists() return false end
    return
end

local qbx = exports.qbx_core
local quiet = {} -- [identifier] = depth: Qbox's group events while this resource changes the list are its own

local function call(name, ...)
    local ok, result, err = pcall(qbx[name], qbx, ...)
    if not ok then
        DebugLog('qbx_core:%s failed: %s', name, tostring(result))
        return false
    end
    if result == false and err then DebugLog('qbx_core:%s: %s', name, type(err) == 'table' and tostring(err.message or err.code) or tostring(err)) end
    return result ~= false
end

-- Runs fn while Qbox's group events for this character are ignored.
local function silently(identifier, fn, ...)
    quiet[identifier] = (quiet[identifier] or 0) + 1
    local ok, result = pcall(fn, ...)
    quiet[identifier] = quiet[identifier] - 1
    if quiet[identifier] <= 0 then quiet[identifier] = nil end
    if not ok then error(result, 0) end
    return result
end

-- The qbx_core player of a character, online or offline.
local function playerData(identifier)
    local ok, player = pcall(qbx.GetPlayerByCitizenId, qbx, identifier)
    if not ok or not player then ok, player = pcall(qbx.GetOfflinePlayer, qbx, identifier) end
    return ok and player and player.PlayerData or nil
end

-- Qbox's list of a character: { [job] = grade }.
---@return table<string, integer>?
local function listOf(identifier)
    local data = playerData(identifier)
    return data and (data.jobs or {}) or nil
end
Qbox.ListOf = listOf

-- Whether Qbox lists the job for the character.
function Qbox.Lists(identifier, job)
    local list = listOf(identifier)
    return list ~= nil and list[job] ~= nil
end

-- Every kept job of the character remembers whether Qbox lists it now. p: the online state, when there is one.
local function refreshMarks(identifier, p)
    local list = listOf(identifier)
    if not list then return end
    local listed = {}
    for job in pairs(list) do listed[#listed + 1] = job end
    DB.SetSynced(identifier, listed)
    if not p then
        local source = Core.GetSourceFromIdentifier(identifier)
        p = source and Players.Get(source)
    end
    if p and p.identifier == identifier then
        for job, entry in pairs(p.jobs) do entry.synced = list[job] ~= nil end
    end
end

local warnedFull = false
local function warnFull(job)
    if warnedFull then return end
    warnedFull = true
    print(('^3[yecoyz_multijob] Qbox\'s job list is full (qbx:max_jobs_per_player %d), so %s is kept by this resource but not listed by Qbox. Set qbx:max_jobs_per_player to at least Config.MaxJobs in server.cfg.^7')
        :format(GetConvarInt('qbx:max_jobs_per_player', 1), job))
end

-- A kept job (or its new grade) into Qbox's list. Returns whether Qbox lists it now.
---@return boolean
function Qbox.Push(identifier, job, grade, p)
    if not IsTracked(job) then return false end
    local added = silently(identifier, call, 'AddPlayerToJob', identifier, job, grade)
    if not added then warnFull(job) end
    refreshMarks(identifier, p)
    return added
end

-- A job out of Qbox's list. Never the job they work (that would make them unemployed): switch them first.
function Qbox.Pull(identifier, job, p)
    if job == DefaultJob then return end
    local data = playerData(identifier)
    if not data or not data.jobs or data.jobs[job] == nil or (data.job and data.job.name == job) then return end
    silently(identifier, call, 'RemovePlayerFromJob', identifier, job)
    refreshMarks(identifier, p)
end

-- Makes `job` the job the character works (online or offline), keeping Qbox's list: it is added there first, and only
-- when the list is full are the other jobs taken out of it (they stay kept here). Returns success.
---@return boolean
function Qbox.SetActive(identifier, job, grade)
    local ok = silently(identifier, function()
        if job ~= DefaultJob and not call('AddPlayerToJob', identifier, job, grade) then
            for other in pairs(listOf(identifier) or {}) do
                if other ~= job then call('RemovePlayerFromJob', identifier, other) end
            end
            if not call('AddPlayerToJob', identifier, job, grade) then return false end
        end
        return call('SetPlayerPrimaryJob', identifier, job)
    end)
    refreshMarks(identifier)
    return ok
end

---------------------------------------------------------------------------------------------------------------------
-- Login: Qbox's list against the kept jobs.
---------------------------------------------------------------------------------------------------------------------
-- Jobs only in Qbox's list were added while this resource didn't see it (or before it was installed): they are kept.
-- Kept jobs Qbox listed before but not anymore were removed while the player was offline: they go. Kept jobs Qbox
-- never listed are offered to it again. Qbox's grade wins (promotions while offline).
function Qbox.OnLoad(p)
    local list = listOf(p.identifier)
    if not list then return end
    local wasListed = {}
    for job, entry in pairs(p.jobs) do wasListed[job] = entry.synced end
    for job, grade in pairs(list) do
        if IsTracked(job) then Players.AddToList(p, job, grade) end
    end
    for _, job in ipairs(Players.Held(p)) do
        local entry = p.jobs[job]
        if list[job] == nil and job ~= p.active then
            if wasListed[job] then
                Players.RemoveFromList(p, job, 'fired')
                Log(p.source, 'fired_offline', ('%s was removed from %s while offline (Qbox)'):format(p.identifier, job), { job = job })
                Players.NoticeLater(p, 'fired_offline', JobLabel(job))
            else
                Qbox.Push(p.identifier, job, entry.grade, p)
            end
        end
    end
    refreshMarks(p.identifier, p)
end

---------------------------------------------------------------------------------------------------------------------
-- Changes other scripts make to Qbox's list while the player is online. The event is the same for gangs, so the
-- player's job list says whether it is about a job.
---------------------------------------------------------------------------------------------------------------------
AddEventHandler('qbx_core:server:onGroupUpdate', function(source, name, grade)
    source = tonumber(source)
    local p = source and Players.Get(source)
    if not p or type(name) ~= 'string' or quiet[p.identifier] or not IsTracked(name) then return end
    local list = listOf(p.identifier) or {}

    if grade ~= nil then
        if list[name] ~= grade then return end -- a gang
        CreateThread(function()
            if Players.Get(source) ~= p then return end
            Players.AddToList(p, name, grade)
            Players.Changed(source)
        end)
        return
    end

    if list[name] ~= nil or not p.jobs[name] then return end
    -- qbx_core's SetJob takes the old job out of the list and then sets the new one: that is a job change, read by
    -- players.lua when the job update comes right after. Only a removal on its own is a fire.
    local seen = p.jobEvents
    SetTimeout(0, function()
        if Players.Get(source) ~= p or not p.jobs[name] or p.jobEvents ~= seen then return end
        if p.active == name then
            -- Removing the job they work makes them unemployed without a job update.
            p.active, p.grade = DefaultJob, 0
            DB.SavePlayer(p.identifier, { active_job = DefaultJob })
        end
        Players.RemoveFromList(p, name, 'fired')
        Players.Changed(source)
    end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------------------------------------------------
CreateThread(function()
    local max = GetConvarInt('qbx:max_jobs_per_player', 1)
    if Config.MaxJobs == 0 or max < Config.MaxJobs then
        print(('^3[yecoyz_multijob] Qbox lists at most %d job(s) per player (qbx:max_jobs_per_player) and this resource keeps %s. Jobs that don\'t fit are still kept and work, but Qbox scripts (qbx_management) won\'t list them. Set  set qbx:max_jobs_per_player %d  in server.cfg.^7')
            :format(max, Config.MaxJobs == 0 and 'any number' or tostring(Config.MaxJobs), Config.MaxJobs == 0 and 10 or Config.MaxJobs))
    end
end)
