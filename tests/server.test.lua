-- Loads the real config, rules and server files against a mocked yecoyz_core, database and FiveM natives and checks
-- the multijob logic: the rules, keeping in step with outside job changes (hires, fires, promotions, offline fires),
-- switching, quitting, limits, grade renumbering and the exports. Run: node tests/run.cjs
local files = ...

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print('ok   ' .. name)
    else failed = failed + 1; print('FAIL ' .. name .. ': ' .. tostring(err)) end
end
local function eq(a, b, what) if a ~= b then error(('%s: expected %s, got %s'):format(what or 'value', tostring(b), tostring(a)), 2) end end
local function truthy(v, what) if not v then error((what or 'value') .. ': expected truthy', 2) end end

---------------------------------------------------------------------------------------------------------------------
-- FiveM natives and oxmysql
---------------------------------------------------------------------------------------------------------------------
local timer = 0
local events, clientEvents, exported, callbacks = {}, {}, {}, {}
function CreateThread(fn) fn() end
function Wait() end
local timers = {}
function SetTimeout(_, fn) timers[#timers + 1] = fn end
local function runTimers() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end
function GetGameTimer() timer = timer + 1; return timer end
function GetCurrentResourceName() return 'yecoyz_multijob' end
function GetResourceState() return 'missing' end
function LoadResourceFile() return nil end
function GetPlayerName(src) return 'player' .. tostring(src) end
function GetPlayerPed(src) return src end
local health, vehicle = {}, {}
function GetEntityHealth(ped) return health[ped] or 200 end
function GetVehiclePedIsIn(ped) return vehicle[ped] or 0 end
function TriggerEvent(name, ...) events[#events + 1] = { name = name, args = { ... } } end
function TriggerClientEvent(name, target, ...) clientEvents[#clientEvents + 1] = { name = name, target = target, args = { ... } } end
function AddEventHandler() end
function RegisterNetEvent() end
function RegisterCommand() end
function exports(name, fn) exported[name] = fn end
json = { encode = function() return '{}' end, decode = function() return {} end }
local noop = { await = function() return {} end }
MySQL = { query = noop, single = noop, scalar = noop, update = { await = function() return 0 end }, insert = noop }

---------------------------------------------------------------------------------------------------------------------
-- The framework behind yecoyz_core
---------------------------------------------------------------------------------------------------------------------
local JOBS = {
    unemployed = { label = 'Unemployed', grades = { 0 } },
    police = { label = 'LSPD', grades = { 0, 1, 2, 3, 4 } },
    sheriff = { label = 'BCSO', grades = { 0, 1, 2 } },
    mechanic = { label = 'Bennys', grades = { 0, 1, 2 } },
    taxi = { label = 'Taxi', grades = { 0 } },
    garbage = { label = 'Garbage', grades = { 0 } },
    gang = { label = 'Gang', grades = { 0 } },
}
local online = {}   -- [src] = { identifier, job, grade, onDuty }
local offline = {}  -- [identifier] = { job, grade }
local jobHandlers = {}

local function normalized(p)
    return { name = p.job, label = JOBS[p.job].label, grade = p.grade, gradeName = 'g' .. p.grade, gradeLabel = 'Rank ' .. p.grade,
        salary = 100 * p.grade, onDuty = p.onDuty == true, isBoss = p.grade >= 4 }
end

Core = {
    Callback = { Register = function(name, fn) callbacks[name] = fn end },
    OnJobUpdated = function(fn) jobHandlers[#jobHandlers + 1] = fn end,
    OnPlayerLoaded = function() end,
    OnPlayerUnloaded = function() end,
}
function Core.GetIdentifier(src) return online[src] and online[src].identifier end
function Core.GetJob(src) return online[src] and normalized(online[src]) end
function Core.GetName(src) return 'First' .. src, 'Last' .. src end
function Core.GetFullName(src) return 'First' .. src .. ' Last' .. src end
function Core.GetPlayers() local l = {}; for s in pairs(online) do l[#l + 1] = s end; table.sort(l); return l end
function Core.GetPlayersByJob(job) local l = {}; for s, p in pairs(online) do if p.job == job then l[#l + 1] = s end end; return l end
function Core.GetDefaultJob() return 'unemployed', 0 end
function Core.HasPermission(src, perm) return online[src] and online[src].admin == true end
function Core.Notify() end
function Core.Log() end
function Core.GetSourceFromIdentifier(id) for s, p in pairs(online) do if p.identifier == id then return s end end end
function Core.GetJobData(name)
    local j = JOBS[name]
    if not j then return nil end
    local grades = {}
    for _, g in ipairs(j.grades) do grades[#grades + 1] = { grade = g, name = 'g' .. g, label = 'Rank ' .. g, salary = 100 * g, isBoss = g >= 4 } end
    return { name = name, label = j.label, grades = grades }
end
function Core.GetJobs() local t = {}; for n, j in pairs(JOBS) do t[n] = { label = j.label, grades = {} } end; return t end
function Core.SetJob(src, job, grade)
    local p = online[src]
    if not p or not JOBS[job] then return false end
    local last = normalized(p)
    p.job, p.grade = job, grade
    for _, h in ipairs(jobHandlers) do h(src, normalized(p), last) end
    return true
end
function Core.SetJobByIdentifier(id, job, grade)
    local src = Core.GetSourceFromIdentifier(id)
    if src then return Core.SetJob(src, job, grade) end
    offline[id] = { job = job, grade = grade }
    return true
end
function Core.SetDuty(src, on)
    online[src].onDuty = on
    for _, h in ipairs(jobHandlers) do h(src, normalized(online[src]), normalized(online[src])) end
    return true
end

---------------------------------------------------------------------------------------------------------------------
-- Load the resource
---------------------------------------------------------------------------------------------------------------------
local ORDER = {
    'config.lua', 'shared/rules.lua', 'open/server.lua', 'server/db.lua', 'server/jobs.lua', 'server/qbox.lua', 'server/integrations.lua',
    'server/players.lua', 'server/actions.lua', 'server/callbacks.lua', 'server/admin.lua', 'server/api.lua', 'server/dev.lua',
}
for _, f in ipairs(ORDER) do
    local chunk, err = load(files[f], '@' .. f)
    assert(chunk, err)
    chunk()
end
Config.Logs = false

-- An in-memory database in place of server/db.lua's queries.
local store = { jobs = {}, players = {} }
local seq = 0
DB.ready = true
function DB.GetJobs(id)
    local rows = {}
    for job, r in pairs(store.jobs[id] or {}) do rows[#rows + 1] = { job = job, grade = r.grade, added_at = r.added_at, last_active = r.last_active, seq = r.seq } end
    table.sort(rows, function(a, b) return a.seq < b.seq end)
    return rows
end
function DB.SaveJob(id, job, grade)
    store.jobs[id] = store.jobs[id] or {}
    local r = store.jobs[id][job]
    if r then r.grade = grade else seq = seq + 1; store.jobs[id][job] = { grade = grade, added_at = seq, last_active = 0, seq = seq } end
end
function DB.RemoveJob(id, job)
    local had = store.jobs[id] and store.jobs[id][job]
    if had then store.jobs[id][job] = nil end
    return had ~= nil
end
function DB.TouchJob(id, job) if store.jobs[id] and store.jobs[id][job] then store.jobs[id][job].last_active = 1 end end
function DB.GetPlayer(id) local p = store.players[id]; return p and { firstname = p.firstname, lastname = p.lastname, active_job = p.active_job, last_switch = p.last_switch or 0 } end
function DB.SavePlayer(id, data)
    local p = store.players[id] or {}
    for k, v in pairs(data) do p[k] = v end
    store.players[id] = p
end
function DB.GetMembers(job)
    local list = {}
    for id, jobs in pairs(store.jobs) do
        if jobs[job] then
            local p = store.players[id] or {}
            list[#list + 1] = { identifier = id, grade = jobs[job].grade, last_active = 0, firstname = p.firstname, lastname = p.lastname, active_job = p.active_job }
        end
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

local function join(src, identifier, job, grade, extra)
    online[src] = { identifier = identifier, job = job, grade = grade, onDuty = false }
    for k, v in pairs(extra or {}) do online[src][k] = v end
    return Players.Load(src)
end
local function leave(src)
    local p = online[src]
    offline[p.identifier] = { job = p.job, grade = p.grade }
    online[src] = nil
    Players.Unload(src)
end
local function held(src)
    local p = Players.Get(src)
    local list = Players.Held(p)
    table.sort(list) -- jobs added in the same second have no fixed order
    return table.concat(list, ',')
end
local function stored(id, job) return store.jobs[id] and store.jobs[id][job] and store.jobs[id][job].grade end
local function resetCooldown(src) Players.Get(src).lastSwitch = 0 end

---------------------------------------------------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------------------------------------------------
local base = { max = 3, defaultJob = 'unemployed', ignore = { 'gang' }, exclusive = { { 'police', 'sheriff' } } }

test('rules: a free slot lets a job in', function()
    eq(Rules.CanAdd(base, { 'police' }, 'mechanic'), true)
end)
test('rules: the limit counts every kept job', function()
    local ok, reason = Rules.CanAdd(base, { 'police', 'mechanic', 'taxi' }, 'garbage')
    eq(ok, false); eq(reason, 'full')
    eq(Rules.CanAdd({ max = 3, unlimited = true, defaultJob = 'unemployed' }, { 'a', 'b', 'c' }, 'd'), true, 'unlimited')
    eq(Rules.CanAdd({ max = 0, defaultJob = 'unemployed' }, { 'a', 'b', 'c', 'd' }, 'e'), true, 'max 0 = no limit')
end)
test('rules: exclusive groups, ignored jobs, the default job and duplicates', function()
    local ok, reason, other = Rules.CanAdd(base, { 'police' }, 'sheriff')
    eq(ok, false); eq(reason, 'exclusive'); eq(other, 'police')
    eq(select(2, Rules.CanAdd(base, {}, 'gang')), 'ignored')
    eq(select(2, Rules.CanAdd(base, {}, 'unemployed')), 'ignored')
    eq(select(2, Rules.CanAdd(base, { 'police' }, 'police')), 'held')
    eq(select(2, Rules.CanAdd(base, {}, '')), 'invalid')
end)
test('rules: a missing grade falls back to the closest one below, else the lowest', function()
    local grades = { { grade = 0 }, { grade = 1 }, { grade = 4 } }
    eq(Rules.ResolveGrade(grades, 4), 4)
    eq(Rules.ResolveGrade(grades, 3), 1)
    eq(Rules.ResolveGrade({ { grade = 2 }, { grade = 5 } }, 1), 2)
    eq(Rules.ResolveGrade({}, 1), nil)
end)
test('rules: cooldown', function()
    eq(Rules.CooldownLeft(nil, 100, 30), 0)
    eq(Rules.CooldownLeft(90, 100, 30), 20)
    eq(Rules.CooldownLeft(50, 100, 30), 0)
    eq(Rules.CooldownLeft(90, 100, 0), 0)
end)
test('rules: grade renumbering only lists real changes', function()
    local changes = Rules.RemapGrades({ [3] = 2, [4] = 3, [1] = 1 }, { 1, 3, 4 })
    eq(#changes, 2)
end)
test('rules: what an outside job change means', function()
    eq(Rules.ClassifyChange({ name = 'police', grade = 1 }, { name = 'police', grade = 1 }, 'unemployed'), 'none')
    eq(Rules.ClassifyChange({ name = 'police', grade = 1 }, { name = 'police', grade = 2 }, 'unemployed'), 'grade')
    eq(Rules.ClassifyChange({ name = 'police', grade = 1 }, { name = 'unemployed', grade = 0 }, 'unemployed'), 'fired')
    eq(Rules.ClassifyChange({ name = 'police', grade = 1 }, { name = 'taxi', grade = 0 }, 'unemployed'), 'replaced')
end)

---------------------------------------------------------------------------------------------------------------------
-- Keeping in step with the framework
---------------------------------------------------------------------------------------------------------------------
Config.Exclusive = { { 'police', 'sheriff' } }
Config.Ignore = { 'gang' }
Config.MaxJobs = 3
Config.Switch.Cooldown = 30

test('load: the framework job is kept', function()
    join(1, 'char:a', 'police', 2)
    eq(held(1), 'police')
    eq(stored('char:a', 'police'), 2)
    eq(store.players['char:a'].active_job, 'police')
end)

test('outside hire: the new job is added and the old one stays', function()
    Core.SetJob(1, 'mechanic', 1) -- a boss menu hires them
    eq(held(1), 'mechanic,police')
    eq(Players.Get(1).active, 'mechanic')
end)

test('switch: back to a kept job at its kept grade', function()
    resetCooldown(1)
    local ok, reason = Actions.Switch(1, 'police')
    eq(ok, true, reason)
    eq(online[1].job, 'police'); eq(online[1].grade, 2)
    eq(held(1), 'mechanic,police', 'nothing lost on our own switch')
end)

test('switch: cooldown, not held, dead, OpenServer hook', function()
    eq(select(2, Actions.Switch(1, 'mechanic')), 'cooldown')
    resetCooldown(1)
    eq(select(2, Actions.Switch(1, 'taxi')), 'not_held')
    health[1] = 0
    eq(select(2, Actions.Switch(1, 'mechanic')), 'dead')
    health[1] = nil
    local original = OpenServer.CanSwitch
    OpenServer.CanSwitch = function() return false, 'Cuffed.' end
    local ok, reason, message = Actions.Switch(1, 'mechanic')
    eq(ok, false); eq(reason, 'blocked'); eq(message, 'Cuffed.')
    OpenServer.CanSwitch = original
end)

test('switch: duty goes off by default', function()
    online[1].onDuty = true
    resetCooldown(1)
    eq(Actions.Switch(1, 'mechanic'), true)
    eq(online[1].onDuty, false)
end)

test('outside promotion: the kept grade follows', function()
    Core.SetJob(1, 'mechanic', 2)
    eq(stored('char:a', 'mechanic'), 2)
    eq(held(1), 'mechanic,police')
end)

test('outside fire: the job leaves the list, the others stay', function()
    Core.SetJob(1, 'unemployed', 0)
    eq(held(1), 'police')
    eq(stored('char:a', 'mechanic'), nil)
end)

test('off work: unemployed by choice keeps every job', function()
    resetCooldown(1)
    eq(Actions.Switch(1, 'police'), true)
    resetCooldown(1)
    eq(Actions.Switch(1, 'unemployed'), true)
    eq(online[1].job, 'unemployed')
    eq(held(1), 'police')
    resetCooldown(1)
    eq(Actions.Switch(1, 'police'), true)
end)

test('limit: a 4th job is refused, admins can force it', function()
    eq(Actions.Add(1, 'mechanic', 0), true)
    eq(Actions.Add(1, 'taxi', 0), true)
    eq(select(2, Actions.Add(1, 'garbage', 0)), 'full')
    eq(Actions.Add(1, 'garbage', 0, { force = true }), true)
    eq(held(1), 'garbage,mechanic,police,taxi')
    eq(Actions.Remove(1, 'garbage'), true)
end)

test('exclusive: sheriff is refused next to police', function()
    eq(Actions.Remove(1, 'taxi'), true)
    eq(select(2, Actions.Add(1, 'sheriff', 0)), 'exclusive')
end)

test('ignored jobs work but are never kept', function()
    Core.SetJob(1, 'gang', 0) -- an outside change to an ignored job
    eq(held(1), 'mechanic,police')
    resetCooldown(1)
    eq(Actions.Switch(1, 'police'), true)
    eq(held(1), 'mechanic,police')
end)

test('offline fire: found on the next login', function()
    leave(1)
    eq(store.players['char:a'].active_job, 'police')
    offline['char:a'] = { job = 'unemployed', grade = 0 } -- a boss menu fired them while offline
    clientEvents = {}
    join(1, 'char:a', 'unemployed', 0)
    eq(held(1), 'mechanic')
    local told = false
    for _, e in ipairs(clientEvents) do if e.name == 'yecoyz_multijob:client:notify' then told = true end end
    eq(told, false, 'not before the screen is ready')
    runTimers()
    for _, e in ipairs(clientEvents) do if e.name == 'yecoyz_multijob:client:notify' and e.target == 1 and e.args[1] == 'fired_offline' then told = true end end
    eq(told, true, 'told after a moment')
end)

test('offline promotion: the grade follows on login', function()
    resetCooldown(1)
    eq(Actions.Switch(1, 'mechanic'), true)
    leave(1)
    join(1, 'char:a', 'mechanic', 1)
    eq(stored('char:a', 'mechanic'), 1)
    eq(held(1), 'mechanic')
end)

test('quit: the job is gone, quitting the current one makes them unemployed', function()
    eq(Actions.Add(1, 'police', 1), true)
    eq(Actions.Quit(1, 'police'), true)
    eq(held(1), 'mechanic')
    eq(Actions.Quit(1, 'mechanic'), true)
    eq(online[1].job, 'unemployed')
    eq(held(1), '')
end)

test('a removed rank falls back on switch', function()
    eq(Actions.Add(1, 'police', 4), true)
    JOBS.police.grades = { 0, 1, 2 }
    ForgetJobData('police')
    resetCooldown(1)
    eq(Actions.Switch(1, 'police'), true)
    eq(online[1].grade, 2)
    eq(stored('char:a', 'police'), 2)
    JOBS.police.grades = { 0, 1, 2, 3, 4 }
    ForgetJobData('police')
end)

test('grade renumbering moves kept grades, but not of online players working the job', function()
    join(2, 'char:b', 'mechanic', 0)
    eq(Actions.Add(2, 'police', 3), true) -- keeps police 3 while working mechanic
    store.jobs['char:off'] = { police = { grade = 4, added_at = 0, last_active = 0, seq = 0 } } -- an offline member
    -- char:a works police at grade 2 now: the framework moves it, so the remap must leave it alone.
    local count = Actions.RemapGrades('police', { [3] = 2, [4] = 3 })
    eq(count, 2)
    eq(stored('char:b', 'police'), 2)
    eq(Players.Get(2).jobs.police.grade, 2)
    eq(stored('char:off', 'police'), 3)
    eq(stored('char:a', 'police'), 2)
end)

test('offline remove of the job they worked makes them unemployed', function()
    store.players['char:off'] = { active_job = 'police' }
    eq(Actions.Remove('char:off', 'police'), true)
    eq(offline['char:off'].job, 'unemployed')
    eq(store.players['char:off'].active_job, 'unemployed')
end)

test('job centre: take a job and start it', function()
    resetCooldown(2)
    eq(Actions.TakeCenterJob(2, 'taxi'), true)
    eq(online[2].job, 'taxi')
    eq(held(2), 'mechanic,police,taxi')
    eq(select(2, Actions.TakeCenterJob(2, 'garbage')), 'full')
end)

---------------------------------------------------------------------------------------------------------------------
-- Exports and callbacks
---------------------------------------------------------------------------------------------------------------------
test('exports: jobs, members, can add', function()
    eq(#exported.GetJobs(2), 3)
    eq(exported.HasJob(2, 'police', 2), true)
    eq(exported.HasJob(2, 'police', 3), false)
    eq(exported.CanAddJob(2, 'garbage'), false)
    local members = exported.GetJobMembers('police')
    local found = false
    for _, m in ipairs(members) do if m.identifier == 'char:b' then found = true; eq(m.active, false) end end
    truthy(found, 'char:b is a police member')
    eq(exported.SetJobGrade('char:b', 'police', 1), true)
    eq(stored('char:b', 'police'), 1)
    eq(select(2, exported.SetJobGrade('char:b', 'police', 9)), 'no_grade')
end)

test('callbacks: the overview and a refused switch', function()
    local res = callbacks['yecoyz_multijob:get'](2)
    truthy(res.ok and res.data, 'overview')
    eq(#res.data.jobs, 3)
    eq(res.data.limits.used, 3)
    eq(res.data.me.active, 'taxi')
    timer = timer + 10000
    local switched = callbacks['yecoyz_multijob:switch'](2, 'police')
    eq(switched.ok, false) -- cooldown after taking the taxi job
    truthy(switched.error and switched.data, 'error and fresh data')
    timer = timer + 10000
    eq(callbacks['yecoyz_multijob:switch'](2, 'bad job!').ok, false)
end)

test('admin callbacks need the permission', function()
    eq(callbacks['yecoyz_multijob:admin:lookup'](2, 1).ok, false)
    online[2].admin = true
    local res = callbacks['yecoyz_multijob:admin:lookup'](2, 1)
    truthy(res.ok and res.data and res.data.identifier == 'char:a', 'lookup')
    eq(callbacks['yecoyz_multijob:admin:add'](2, 1, 'sheriff', 1).ok, true)
end)

print(('\n%d passed, %d failed'):format(passed, failed))
return failed
