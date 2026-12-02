-- Qbox: the resource against a fake qbx_core that behaves like the real one (qbx_core 1.24, server/player.lua):
-- its own job list with a size limit (qbx:max_jobs_per_player), SetJob that takes the old job out of the list
-- (qbx:setjob_replaces), group events that fire right away, RemovePlayerFromJob on the job they work making them
-- unemployed without a job update, AddPlayerToJob on the job they work setting it as primary again.
-- Run: node tests/run.cjs
local files = ...
local say = print

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; say('ok   ' .. name)
    else failed = failed + 1; say('FAIL ' .. name .. ': ' .. tostring(err)) end
end
local function eq(a, b, what) if a ~= b then error(('%s: expected %s, got %s'):format(what or 'value', tostring(b), tostring(a)), 2) end end

---------------------------------------------------------------------------------------------------------------------
-- FiveM natives and oxmysql. Threads and timeouts run when runTimers() is called (later, like in game).
---------------------------------------------------------------------------------------------------------------------
local timer = 0
local timers, handlers, clientEvents, exported = {}, {}, {}, {}
function CreateThread(fn) timers[#timers + 1] = fn end
function SetTimeout(_, fn) timers[#timers + 1] = fn end
local function runTimers()
    while #timers > 0 do
        local list = timers; timers = {}
        for _, fn in ipairs(list) do fn() end
    end
end
function Wait() end
function GetGameTimer() timer = timer + 1; return timer end
function GetCurrentResourceName() return 'yecoyz_multijob' end
function GetResourceState() return 'missing' end
function LoadResourceFile() return nil end
function GetConvarInt(_, default) return default end
function GetPlayerName(src) return 'player' .. tostring(src) end
function GetPlayerPed(src) return src end
function GetEntityHealth() return 200 end
function GetVehiclePedIsIn() return 0 end
function TriggerEvent() end
function TriggerClientEvent(name, target, ...) clientEvents[#clientEvents + 1] = { name = name, target = target, args = { ... } } end
function AddEventHandler(name, fn) handlers[name] = fn end
function RegisterNetEvent() end
function RegisterCommand() end
local noop = { await = function() return {} end }
MySQL = { query = noop, single = noop, scalar = noop, update = { await = function() return 0 end }, insert = noop }
json = { encode = function() return '{}' end, decode = function() return {} end }
print = function() end -- the resource's console warnings

---------------------------------------------------------------------------------------------------------------------
-- qbx_core
---------------------------------------------------------------------------------------------------------------------
local JOBS = {
    unemployed = { 0 }, police = { 0, 1, 2, 3, 4 }, mechanic = { 0, 1, 2 }, taxi = { 0 }, garbage = { 0 },
}
local LABELS = { unemployed = 'Unemployed', police = 'LSPD', mechanic = 'Bennys', taxi = 'Taxi', garbage = 'Garbage' }
local qb = { max = 3, replaces = true }
local chars = {} -- [citizenid] = { source?, job, grade, jobs = { [job] = grade } }
local jobHandlers = {}

local function hasGrade(job, grade)
    for _, g in ipairs(JOBS[job] or {}) do if g == grade then return true end end
    return false
end
local function size(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function normalized(c)
    return { name = c.job, label = LABELS[c.job], grade = c.grade, gradeName = 'g' .. c.grade, gradeLabel = 'Rank ' .. c.grade,
        salary = 0, onDuty = false, isBoss = c.grade >= 4 }
end
local function jobUpdate(c) if c.source then for _, h in ipairs(jobHandlers) do h(c.source, normalized(c)) end end end
local function groupUpdate(c, name, grade)
    if c.source and handlers['qbx_core:server:onGroupUpdate'] then handlers['qbx_core:server:onGroupUpdate'](c.source, name, grade) end
end
local function data(cid, c)
    return { PlayerData = { citizenid = cid, source = c.source, job = { name = c.job, grade = { level = c.grade } }, jobs = c.jobs } }
end

local qbx = {}
function qbx.GetPlayerByCitizenId(_, cid) local c = chars[cid]; if c and c.source then return data(cid, c) end end
function qbx.GetOfflinePlayer(_, cid)
    local c = chars[cid]
    if not c then return nil end
    local copy = {}
    for k, v in pairs(c.jobs) do copy[k] = v end
    return { PlayerData = { citizenid = cid, job = { name = c.job, grade = { level = c.grade } }, jobs = copy } }
end
function qbx.SetPlayerPrimaryJob(_, cid, job)
    local c = chars[cid]
    if not c then return false, { code = 'player_not_found' } end
    local grade = job == 'unemployed' and 0 or c.jobs[job]
    if not grade then return false, { code = 'player_not_in_job' } end
    c.job, c.grade = job, grade
    jobUpdate(c)
    return true
end
function qbx.AddPlayerToJob(_, cid, job, grade)
    grade = tonumber(grade) or 0
    if job == 'unemployed' then return false, { code = 'unemployed' } end
    if not hasGrade(job, grade) then return false, { code = 'job_missing_grade' } end
    local c = chars[cid]
    if not c then return false, { code = 'player_not_found' } end
    if c.jobs[job] == grade then return true end
    if size(c.jobs) >= qb.max and not c.jobs[job] then return false, { code = 'max_jobs' } end
    c.jobs[job] = grade
    groupUpdate(c, job, grade)
    if c.job == job then qbx.SetPlayerPrimaryJob(nil, cid, job) end
    return true
end
function qbx.RemovePlayerFromJob(_, cid, job)
    if job == 'unemployed' then return false, { code = 'unemployed' } end
    local c = chars[cid]
    if not c then return false, { code = 'player_not_found' } end
    if not c.jobs[job] then return true end
    c.jobs[job] = nil
    if c.job == job then c.job, c.grade = 'unemployed', 0 end
    groupUpdate(c, job)
    return true
end
function qbx.SetJob(_, cid, job, grade)
    local c = chars[cid]
    if qb.replaces and c.job ~= 'unemployed' then
        if not qbx.RemovePlayerFromJob(nil, cid, c.job) then return false end
    end
    if job ~= 'unemployed' and not qbx.AddPlayerToJob(nil, cid, job, grade) then return false end
    return qbx.SetPlayerPrimaryJob(nil, cid, job)
end
-- A gang with the same event.
function qbx.AddPlayerToGang(_, cid, gang, grade) groupUpdate(chars[cid], gang, grade) end

exports = setmetatable({ qbx_core = qbx }, { __call = function(_, name, fn) exported[name] = fn end })

---------------------------------------------------------------------------------------------------------------------
-- yecoyz_core on Qbox
---------------------------------------------------------------------------------------------------------------------
local function bySource(src) for cid, c in pairs(chars) do if c.source == src then return cid, c end end end
Core = {
    Framework = 'qbox',
    Callback = { Register = function() end },
    OnJobUpdated = function(fn) jobHandlers[#jobHandlers + 1] = fn end,
    OnPlayerLoaded = function() end,
    OnPlayerUnloaded = function() end,
}
function Core.GetIdentifier(src) return (bySource(src)) end
function Core.GetJob(src) local _, c = bySource(src); return c and normalized(c) end
function Core.GetName(src) return 'First' .. src, 'Last' .. src end
function Core.GetFullName(src) return 'First' .. src .. ' Last' .. src end
function Core.GetPlayers() local l = {}; for _, c in pairs(chars) do if c.source then l[#l + 1] = c.source end end; return l end
function Core.GetPlayersByJob(job) local l = {}; for _, c in pairs(chars) do if c.source and c.job == job then l[#l + 1] = c.source end end; return l end
function Core.GetDefaultJob() return 'unemployed', 0 end
function Core.HasPermission() return false end
function Core.Log() end
function Core.GetSourceFromIdentifier(cid) return chars[cid] and chars[cid].source end
function Core.GetJobData(name)
    if not JOBS[name] then return nil end
    local grades = {}
    for _, g in ipairs(JOBS[name]) do grades[#grades + 1] = { grade = g, name = 'g' .. g, label = 'Rank ' .. g, salary = 0, isBoss = g >= 4 } end
    return { name = name, label = LABELS[name], grades = grades }
end
function Core.GetJobs() return {} end
function Core.SetJob(src, job, grade) return qbx.SetJob(nil, (bySource(src)), job, grade) ~= false end
function Core.SetJobByIdentifier(cid, job, grade) return qbx.SetJob(nil, cid, job, grade) ~= false end
function Core.SetDuty() return true end

---------------------------------------------------------------------------------------------------------------------
-- Load the resource, with an in-memory database
---------------------------------------------------------------------------------------------------------------------
for _, f in ipairs({
    'config.lua', 'shared/rules.lua', 'open/server.lua', 'server/db.lua', 'server/jobs.lua', 'server/qbox.lua',
    'server/integrations.lua', 'server/players.lua', 'server/actions.lua', 'server/callbacks.lua', 'server/admin.lua',
    'server/api.lua',
}) do
    local chunk, err = load(files[f], '@' .. f)
    assert(chunk, err)
    chunk()
end
Config.Logs = false
Config.MaxJobs = 3
Config.Switch.Cooldown = 0
timers = {} -- start-up threads (database, warnings)

local store = { jobs = {}, players = {} }
local seq = 0
DB.ready = true
function DB.GetJobs(id)
    local rows = {}
    for job, r in pairs(store.jobs[id] or {}) do rows[#rows + 1] = { job = job, grade = r.grade, added_at = r.seq, last_active = 0, synced = r.synced == true, seq = r.seq } end
    table.sort(rows, function(a, b) return a.seq < b.seq end)
    return rows
end
function DB.SaveJob(id, job, grade)
    store.jobs[id] = store.jobs[id] or {}
    local r = store.jobs[id][job]
    if r then r.grade = grade else seq = seq + 1; store.jobs[id][job] = { grade = grade, seq = seq, synced = false } end
end
function DB.RemoveJob(id, job)
    local had = store.jobs[id] and store.jobs[id][job]
    if had then store.jobs[id][job] = nil end
    return had ~= nil
end
function DB.SetSynced(id, listed)
    local set = {}
    for _, job in ipairs(listed) do set[job] = true end
    for job, r in pairs(store.jobs[id] or {}) do r.synced = set[job] == true end
end
function DB.TouchJob() end
function DB.GetPlayer(id) local p = store.players[id]; return p and { active_job = p.active_job, last_switch = 0 } end
function DB.SavePlayer(id, values)
    local p = store.players[id] or {}
    for k, v in pairs(values) do p[k] = v end
    store.players[id] = p
end
function DB.GetMembers(job)
    local list = {}
    for id, jobs in pairs(store.jobs) do
        if jobs[job] then list[#list + 1] = { identifier = id, grade = jobs[job].grade, last_active = 0, active_job = (store.players[id] or {}).active_job } end
    end
    return list
end
function DB.RemapGrades(job, changes, skip)
    local skipSet, map, count = {}, {}, 0
    for _, id in ipairs(skip or {}) do skipSet[id] = true end
    for _, c in ipairs(changes) do map[c.from] = c.to end
    for id, jobs in pairs(store.jobs) do
        local r = jobs[job]
        if r and not skipSet[id] and map[r.grade] then r.grade = map[r.grade]; count = count + 1 end
    end
    return count
end

local function join(src, cid)
    chars[cid].source = src
    local p = Players.Load(src)
    runTimers()
    return p
end
local function leave(cid)
    Players.Unload(chars[cid].source)
    chars[cid].source = nil
end
local function sorted(t)
    local list = {}
    for k in pairs(t) do list[#list + 1] = k end
    table.sort(list)
    return table.concat(list, ',')
end
local function ours(cid) return sorted(store.jobs[cid] or {}) end
local function theirs(cid) return sorted(chars[cid].jobs) end
local function src(cid) return chars[cid].source end
local function told(source, key)
    for _, e in ipairs(clientEvents) do if e.target == source and e.args[1] == key then return true end end
    return false
end

---------------------------------------------------------------------------------------------------------------------
-- Tests
---------------------------------------------------------------------------------------------------------------------
test('login: jobs in Qbox\'s list are taken in', function()
    chars['A'] = { job = 'police', grade = 2, jobs = { police = 2, garbage = 0 } }
    join(1, 'A')
    eq(ours('A'), 'garbage,police')
    eq(store.jobs['A'].police.grade, 2)
    eq(store.jobs['A'].police.synced, true, 'marked')
end)

test('a job added here goes into Qbox\'s list', function()
    eq(Actions.Add(1, 'taxi', 0), true)
    runTimers()
    eq(theirs('A'), 'garbage,police,taxi')
    eq(store.jobs['A'].taxi.synced, true)
end)

test('switch and off work only change the primary job, Qbox\'s list stays whole', function()
    eq(Actions.Switch(1, 'taxi'), true)
    runTimers()
    eq(chars['A'].job, 'taxi')
    eq(theirs('A'), 'garbage,police,taxi')
    eq(Actions.Switch(1, 'unemployed'), true)
    runTimers()
    eq(chars['A'].job, 'unemployed')
    eq(theirs('A'), 'garbage,police,taxi')
    eq(ours('A'), 'garbage,police,taxi')
    eq(Actions.Switch(1, 'police'), true)
    runTimers()
    eq(chars['A'].job, 'police'); eq(chars['A'].grade, 2)
end)

test('a gang update with the same event is left alone', function()
    qbx.AddPlayerToGang(nil, 'A', 'ballas', 0)
    runTimers()
    eq(ours('A'), 'garbage,police,taxi')
end)

test('quit a job: it leaves Qbox\'s list too', function()
    eq(Actions.Quit(1, 'garbage'), true)
    runTimers()
    eq(theirs('A'), 'police,taxi')
    eq(ours('A'), 'police,taxi')
end)

test('qbx_management hire: the new job is kept, the old one stays', function()
    qbx.AddPlayerToJob(nil, 'A', 'mechanic', 0)
    qbx.SetPlayerPrimaryJob(nil, 'A', 'mechanic')
    runTimers()
    eq(ours('A'), 'mechanic,police,taxi')
    eq(Players.Get(1).active, 'mechanic')
end)

test('qbx_management promotion of a job they don\'t work now', function()
    qbx.AddPlayerToJob(nil, 'A', 'police', 4)
    runTimers()
    eq(store.jobs['A'].police.grade, 4)
    eq(Players.Get(1).jobs.police.grade, 4)
end)

test('qbx_management fire of a second job', function()
    qbx.RemovePlayerFromJob(nil, 'A', 'taxi')
    runTimers()
    eq(ours('A'), 'mechanic,police')
end)

test('qbx_management fire of the job they work: gone, and unemployed', function()
    qbx.RemovePlayerFromJob(nil, 'A', 'mechanic')
    runTimers()
    eq(ours('A'), 'police')
    eq(Players.Get(1).active, 'unemployed')
    eq(store.players['A'].active_job, 'unemployed')
end)

test('another script\'s SetJob (setjob_replaces): new job kept, the old one back in Qbox\'s list', function()
    eq(Actions.Switch(1, 'police'), true)
    runTimers()
    Core.SetJob(1, 'garbage', 0) -- qbx_core takes police out of its list first
    runTimers()
    eq(ours('A'), 'garbage,police')
    eq(Players.Get(1).active, 'garbage')
    eq(theirs('A'), 'garbage,police')
end)

test('another script\'s SetJob to unemployed is a fire', function()
    Core.SetJob(1, 'unemployed', 0)
    runTimers()
    eq(ours('A'), 'police')
    eq(theirs('A'), 'police')
end)

test('offline: a job Qbox removed is gone at the next login, with a message', function()
    eq(Actions.Add(1, 'taxi', 0), true)
    runTimers()
    leave('A')
    qbx.RemovePlayerFromJob(nil, 'A', 'taxi') -- qbx_management fires them while offline
    clientEvents = {}
    join(1, 'A')
    eq(ours('A'), 'police')
    eq(told(1, 'fired_offline'), true)
end)

test('offline: a job added to Qbox\'s list is kept at the next login', function()
    leave('A')
    qbx.AddPlayerToJob(nil, 'A', 'mechanic', 1)
    join(1, 'A')
    eq(ours('A'), 'mechanic,police')
    eq(store.jobs['A'].mechanic.grade, 1)
end)

test('offline remove and grade from another script reach Qbox\'s list', function()
    leave('A')
    eq(Actions.SetGrade('A', 'mechanic', 2), true)
    eq(chars['A'].jobs.mechanic, 2)
    eq(Actions.Remove('A', 'mechanic'), true)
    eq(theirs('A'), 'police')
    eq(ours('A'), 'police')
    join(1, 'A')
end)

test('grade renumbering reaches Qbox\'s list of offline members', function()
    leave('A')
    store.players['A'].active_job = 'unemployed'
    chars['A'].job, chars['A'].grade = 'unemployed', 0
    eq(Actions.RemapGrades('police', { [4] = 3 }), 1)
    eq(chars['A'].jobs.police, 3)
    join(1, 'A')
    eq(Players.Get(1).jobs.police.grade, 3)
end)

-- Qbox's default: one job in its list.
test('max 1: kept jobs that don\'t fit stay kept', function()
    qb.max = 1
    chars['B'] = { job = 'police', grade = 1, jobs = { police = 1 } }
    join(2, 'B')
    eq(Actions.Add(2, 'taxi', 0), true)
    eq(Actions.Add(2, 'mechanic', 0), true)
    runTimers()
    eq(ours('B'), 'mechanic,police,taxi')
    eq(theirs('B'), 'police')
    eq(store.jobs['B'].taxi.synced, false)
end)

test('max 1: switching moves Qbox\'s one job along', function()
    eq(Actions.Switch(2, 'taxi'), true)
    runTimers()
    eq(chars['B'].job, 'taxi')
    eq(theirs('B'), 'taxi')
    eq(store.jobs['B'].police.synced, false, 'police unmarked once Qbox dropped it')
    eq(Actions.Switch(2, 'unemployed'), true)
    runTimers()
    eq(Actions.Switch(2, 'mechanic'), true)
    runTimers()
    eq(chars['B'].job, 'mechanic')
    eq(theirs('B'), 'mechanic')
    eq(ours('B'), 'mechanic,police,taxi')
end)

test('max 1: nothing is lost over two logins', function()
    leave('B'); join(2, 'B')
    eq(ours('B'), 'mechanic,police,taxi')
    leave('B'); join(2, 'B')
    eq(ours('B'), 'mechanic,police,taxi')
    eq(Players.Get(2).active, 'mechanic')
end)

test('max 1: another script\'s SetJob still keeps the old job here', function()
    Core.SetJob(2, 'garbage', 0)
    runTimers()
    eq(ours('B'), 'garbage,mechanic,police,taxi')
    eq(theirs('B'), 'garbage')
    leave('B'); join(2, 'B')
    eq(ours('B'), 'garbage,mechanic,police,taxi')
end)

say(('\n%d passed, %d failed'):format(passed, failed))
return failed
