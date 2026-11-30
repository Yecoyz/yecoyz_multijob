-- The multijob rules as plain functions (no natives, no database), so they can be tested on their own.
-- Every function takes the config part it needs, so tests can pass their own.
Rules = {}

local function inList(list, value)
    for i = 1, #(list or {}) do
        if list[i] == value then return true end
    end
    return false
end

-- Jobs the multijob never keeps: the default job and Config.Ignore.
---@param job string
---@param defaultJob string
---@param ignore string[]?
---@return boolean
function Rules.IsTracked(job, defaultJob, ignore)
    if type(job) ~= 'string' or job == '' then return false end
    if job == defaultJob then return false end
    return not inList(ignore, job)
end

-- The exclusive group (Config.Exclusive) a job is in, or nil.
local function groupOf(exclusive, job)
    for i = 1, #(exclusive or {}) do
        if inList(exclusive[i], job) then return exclusive[i] end
    end
    return nil
end

-- Whether a player holding `held` (job names) may get `job` on top.
-- rules = { max, unlimited, defaultJob, ignore, exclusive }. Returns true, or false and a reason:
-- 'invalid', 'ignored', 'held', 'full', 'exclusive'.
---@return boolean ok
---@return string? reason
---@return string? other the job in the way ('exclusive')
function Rules.CanAdd(rules, held, job)
    if type(job) ~= 'string' or job == '' then return false, 'invalid' end
    if not Rules.IsTracked(job, rules.defaultJob, rules.ignore) then return false, 'ignored' end
    if inList(held, job) then return false, 'held' end

    local group = groupOf(rules.exclusive, job)
    if group then
        for i = 1, #held do
            if held[i] ~= job and inList(group, held[i]) then return false, 'exclusive', held[i] end
        end
    end

    local max = tonumber(rules.max) or 0
    if not rules.unlimited and max > 0 and #held >= max then return false, 'full' end
    return true
end

-- The grade to use when a stored grade may not exist anymore (ranks deleted or renumbered in a boss menu):
-- the wanted grade if it exists, else the highest grade below it, else the lowest grade. grades = sorted or not list
-- of { grade = n }. nil when the job has no grades.
---@param grades { grade: integer }[]
---@param wanted integer
---@return integer?
function Rules.ResolveGrade(grades, wanted)
    if type(grades) ~= 'table' or #grades == 0 then return nil end
    wanted = tonumber(wanted) or 0
    local below, lowest
    for i = 1, #grades do
        local g = tonumber(grades[i].grade)
        if g then
            if g == wanted then return g end
            if g < wanted and (not below or g > below) then below = g end
            if not lowest or g < lowest then lowest = g end
        end
    end
    return below or lowest
end

-- Seconds left before the next switch (0 = may switch now).
---@param last number? os.time() of the last switch
---@param now number
---@param cooldown number seconds
---@return integer
function Rules.CooldownLeft(last, now, cooldown)
    cooldown = tonumber(cooldown) or 0
    if not last or cooldown <= 0 then return 0 end
    local left = (last + cooldown) - now
    return left > 0 and math.ceil(left) or 0
end

-- Applies a grade renumbering ({ [old] = new }) to a list of stored grades. Returns the changed entries as
-- { { from, to } } so the caller can write only those.
---@param map table<integer, integer>
---@param grades integer[]
---@return { from: integer, to: integer }[]
function Rules.RemapGrades(map, grades)
    local changes = {}
    if type(map) ~= 'table' then return changes end
    for i = 1, #grades do
        local to = tonumber(map[grades[i]]) or tonumber(map[tostring(grades[i])])
        if to and to ~= grades[i] then changes[#changes + 1] = { from = grades[i], to = to } end
    end
    return changes
end

-- What happened when the framework job changed and the multijob didn't do it itself.
-- Returns 'none' (same job, nothing to do), 'grade' (same job, new grade), 'fired' (the old job was taken away) or
-- 'replaced' (a new job; the old one stays or goes depending on keepOld).
---@param old { name: string, grade: integer }?
---@param new { name: string, grade: integer }
---@param defaultJob string
---@return string
function Rules.ClassifyChange(old, new, defaultJob)
    if not old or not old.name then return 'replaced' end
    if old.name == new.name then
        return (tonumber(old.grade) or 0) ~= (tonumber(new.grade) or 0) and 'grade' or 'none'
    end
    if new.name == defaultJob then return 'fired' end
    return 'replaced'
end
