-- Database: the jobs every character keeps, and per character the job they worked last (to catch changes made
-- while they were offline) and a copy of their name (for boss menus listing offline members).
DB = { ready = false }

local function createTables()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `yecoyz_multijob_jobs` (
            `identifier` varchar(64) NOT NULL,
            `job` varchar(64) NOT NULL,
            `grade` int(11) NOT NULL DEFAULT 0,
            `added_at` int(11) unsigned NOT NULL DEFAULT 0,
            `last_active` int(11) unsigned NOT NULL DEFAULT 0,
            `synced` tinyint(1) NOT NULL DEFAULT 0,
            PRIMARY KEY (`identifier`, `job`),
            KEY `job` (`job`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `yecoyz_multijob_players` (
            `identifier` varchar(64) NOT NULL,
            `firstname` varchar(64) DEFAULT NULL,
            `lastname` varchar(64) DEFAULT NULL,
            `active_job` varchar(64) DEFAULT NULL,
            `last_switch` int(11) unsigned NOT NULL DEFAULT 0,
            PRIMARY KEY (`identifier`)
        )
    ]])
    -- `synced` (Qbox: whether qbx_core's job list has the job) came after the first tables.
    local column = MySQL.scalar.await([[
        SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'yecoyz_multijob_jobs' AND COLUMN_NAME = 'synced'
    ]])
    if (tonumber(column) or 0) == 0 then
        MySQL.query.await('ALTER TABLE `yecoyz_multijob_jobs` ADD COLUMN `synced` tinyint(1) NOT NULL DEFAULT 0 AFTER `last_active`')
    end
end

CreateThread(function()
    local ok, err = pcall(createTables)
    if not ok then
        print(('^1[yecoyz_multijob] could not create the database tables: %s^7'):format(tostring(err)))
        return
    end
    DB.ready = true
    TriggerEvent('yecoyz_multijob:server:dbReady')
end)

-- Waits until the tables exist (max 15 s). Returns false when the database never came up.
function DB.Wait()
    local untilTime = GetGameTimer() + 15000
    while not DB.ready and GetGameTimer() < untilTime do Wait(100) end
    return DB.ready
end

---@param identifier string
---@return { job: string, grade: integer, added_at: integer, last_active: integer, synced: boolean }[]
function DB.GetJobs(identifier)
    local rows = MySQL.query.await('SELECT `job`, `grade`, `added_at`, `last_active`, `synced` FROM `yecoyz_multijob_jobs` WHERE `identifier` = ? ORDER BY `added_at`', { identifier }) or {}
    for i = 1, #rows do
        rows[i].grade = tonumber(rows[i].grade) or 0
        rows[i].added_at = tonumber(rows[i].added_at) or 0
        rows[i].last_active = tonumber(rows[i].last_active) or 0
        rows[i].synced = rows[i].synced == true or tonumber(rows[i].synced) == 1
    end
    return rows
end

-- Qbox: marks which of the character's kept jobs qbx_core's job list has (`listed`), the others are unmarked.
---@param listed string[]
function DB.SetSynced(identifier, listed)
    if #listed == 0 then
        MySQL.update.await('UPDATE `yecoyz_multijob_jobs` SET `synced` = 0 WHERE `identifier` = ?', { identifier })
        return
    end
    local marks, params = {}, {}
    for i = 1, #listed do marks[i] = '?'; params[i] = listed[i] end
    params[#params + 1] = identifier
    MySQL.update.await(('UPDATE `yecoyz_multijob_jobs` SET `synced` = (`job` IN (%s)) WHERE `identifier` = ?'):format(table.concat(marks, ',')), params)
end

-- Adds the job or changes its grade.
function DB.SaveJob(identifier, job, grade)
    MySQL.query.await([[
        INSERT INTO `yecoyz_multijob_jobs` (`identifier`, `job`, `grade`, `added_at`) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE `grade` = VALUES(`grade`)
    ]], { identifier, job, grade, os.time() })
end

function DB.RemoveJob(identifier, job)
    return (MySQL.update.await('DELETE FROM `yecoyz_multijob_jobs` WHERE `identifier` = ? AND `job` = ?', { identifier, job }) or 0) > 0
end

function DB.TouchJob(identifier, job)
    MySQL.update.await('UPDATE `yecoyz_multijob_jobs` SET `last_active` = ? WHERE `identifier` = ? AND `job` = ?', { os.time(), identifier, job })
end

---@return { firstname: string?, lastname: string?, active_job: string?, last_switch: integer }?
function DB.GetPlayer(identifier)
    local row = MySQL.single.await('SELECT `firstname`, `lastname`, `active_job`, `last_switch` FROM `yecoyz_multijob_players` WHERE `identifier` = ?', { identifier })
    if row then row.last_switch = tonumber(row.last_switch) or 0 end
    return row
end

-- data = { firstname?, lastname?, active_job?, last_switch? }; nil fields keep what is stored.
function DB.SavePlayer(identifier, data)
    MySQL.query.await([[
        INSERT INTO `yecoyz_multijob_players` (`identifier`, `firstname`, `lastname`, `active_job`, `last_switch`)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            `firstname` = COALESCE(?, `firstname`), `lastname` = COALESCE(?, `lastname`),
            `active_job` = COALESCE(?, `active_job`), `last_switch` = COALESCE(?, `last_switch`)
    ]], {
        identifier, data.firstname, data.lastname, data.active_job, data.last_switch or 0,
        data.firstname, data.lastname, data.active_job, data.last_switch,
    })
end

-- Everyone keeping a job, with the name copy: { identifier, grade, firstname, lastname, active_job, last_active }.
function DB.GetMembers(job)
    local rows = MySQL.query.await([[
        SELECT j.`identifier`, j.`grade`, j.`last_active`, p.`firstname`, p.`lastname`, p.`active_job`
        FROM `yecoyz_multijob_jobs` j
        LEFT JOIN `yecoyz_multijob_players` p ON p.`identifier` = j.`identifier`
        WHERE j.`job` = ?
    ]], { job }) or {}
    for i = 1, #rows do
        rows[i].grade = tonumber(rows[i].grade) or 0
        rows[i].last_active = tonumber(rows[i].last_active) or 0
    end
    return rows
end

-- Renumbers grades of a job in one statement (so swaps and chains like 3->2, 4->3 never collide).
-- changes = { { from, to } }, skip = identifiers left alone. Returns the number of rows changed.
function DB.RemapGrades(job, changes, skip)
    if #changes == 0 then return 0 end
    local cases, params, list = {}, {}, {}
    for i = 1, #changes do
        cases[#cases + 1] = 'WHEN ? THEN ?'
        params[#params + 1] = changes[i].from
        params[#params + 1] = changes[i].to
    end
    params[#params + 1] = job
    for i = 1, #changes do
        list[#list + 1] = '?'
        params[#params + 1] = changes[i].from
    end
    local without = ''
    if skip and #skip > 0 then
        local marks = {}
        for i = 1, #skip do
            marks[i] = '?'
            params[#params + 1] = skip[i]
        end
        without = (' AND `identifier` NOT IN (%s)'):format(table.concat(marks, ','))
    end
    local sql = ('UPDATE `yecoyz_multijob_jobs` SET `grade` = CASE `grade` %s END WHERE `job` = ? AND `grade` IN (%s)%s')
        :format(table.concat(cases, ' '), table.concat(list, ','), without)
    return MySQL.update.await(sql, params) or 0
end
