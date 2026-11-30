-- Job information from the framework (through yecoyz_core), shared helpers: locale, messages, logs, permissions.
local RES = GetCurrentResourceName()
local CACHE_MS = 30000

local function loadLocale(name)
    local raw = LoadResourceFile(RES, ('locales/%s.json'):format(name))
    local ok, data = pcall(json.decode, raw or '')
    return ok and type(data) == 'table' and data or {}
end

local english = loadLocale('en')
local chosen = Config.Locale ~= 'en' and loadLocale(Config.Locale) or {}

---@param key string
---@return string
function L(key, ...)
    local text = chosen[key] or english[key] or key
    if select('#', ...) > 0 then
        local ok, formatted = pcall(string.format, text, ...)
        if ok then return formatted end
    end
    return text
end

function DebugLog(text, ...)
    if not Config.Debug then return end
    print(('[yecoyz_multijob] ' .. text):format(...))
end

-- The default job ('unemployed') from yecoyz_core.
DefaultJob = 'unemployed'
CreateThread(function()
    local ok, job = pcall(Core.GetDefaultJob)
    if ok and type(job) == 'string' then DefaultJob = job end
end)

function IsTracked(job)
    return Rules.IsTracked(job, DefaultJob, Config.Ignore)
end

---------------------------------------------------------------------------------------------------------------------
-- Job data: { name, label, grades = { { grade, name, label, salary, isBoss } } }, cached for a short while
-- (on ESX it is read from the database).
---------------------------------------------------------------------------------------------------------------------
local cache = {} -- [job] = { data, at }

---@param job string
---@return { name: string, label: string, grades: table[] }?
function JobData(job)
    if type(job) ~= 'string' or job == '' then return nil end
    local entry = cache[job]
    local now = GetGameTimer()
    if entry and now - entry.at < CACHE_MS then return entry.data end
    local ok, data = pcall(Core.GetJobData, job)
    if not ok or type(data) ~= 'table' then data = nil end
    cache[job] = { data = data, at = now }
    return data
end

function ForgetJobData(job)
    if job then cache[job] = nil else cache = {} end
end

---@return table? grade { grade, name, label, salary, isBoss }
function GradeData(job, grade)
    local data = JobData(job)
    if not data then return nil end
    for _, g in ipairs(data.grades or {}) do
        if g.grade == grade then return g end
    end
    return nil
end

function JobLabel(job)
    if job == DefaultJob then return L('default_job') end
    local data = JobData(job)
    return data and data.label or job
end

function JobIcon(job)
    return Config.Icons[job] or 'briefcase'
end

---------------------------------------------------------------------------------------------------------------------
-- Messages, logs, permissions
---------------------------------------------------------------------------------------------------------------------
-- A message to a player, translated on the server. The client shows it on the tablet while the app is in use,
-- otherwise as a yecoyz_core notification.
---@param source integer
---@param key string locale key
---@param kind string 'info' | 'success' | 'error' | 'warning'
function Notify(source, key, kind, ...)
    TriggerClientEvent('yecoyz_multijob:client:notify', source, L(key, ...), kind or 'info')
end

function NotifyText(source, text, kind)
    TriggerClientEvent('yecoyz_multijob:client:notify', source, text, kind or 'info')
end

-- Core.Log came in a later yecoyz_core than this resource needs, so it is called through pcall.
function Log(source, event, message, data)
    if not Config.Logs then return end
    local ok = pcall(Core.Log, source, event, message, data)
    if not ok and Config.Debug then print(('[yecoyz_multijob] %s: %s'):format(event, message)) end
end

function IsAdmin(source)
    local perm = Config.Admin.Permission
    if not perm then return false end
    local ok, allowed = pcall(Core.HasPermission, source, perm)
    return ok and allowed == true
end

function HasUnlimited(source)
    if not Config.Unlimited or not source then return false end
    local ok, allowed = pcall(Core.HasPermission, source, Config.Unlimited)
    return ok and allowed == true
end

-- Strings from the client: control characters removed, length checked.
function CleanName(value, max)
    if type(value) ~= 'string' then return nil end
    if #value == 0 or #value > (max or 64) then return nil end
    if not value:match('^[%w_%-]+$') then return nil end
    return value
end
