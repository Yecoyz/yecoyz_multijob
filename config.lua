Config = {}

-- Language file in locales/ (en, sv). Missing texts fall back to English.
Config.Locale = 'en'

-- Print extra information to the server console.
Config.Debug = false

---------------------------------------------------------------------------------------------------------------------
-- Jobs a player can keep
---------------------------------------------------------------------------------------------------------------------
-- How many jobs a player can keep, the job they work right now included. 0 = no limit.
Config.MaxJobs = 3

-- Players with this permission (ace, or the ESX group / QBCore permission) have no limit. false = nobody.
Config.Unlimited = 'group.admin'

-- Jobs this script never keeps in the list (they still work as the player's job, but are lost on a switch like
-- without a multijob). Use it for jobs you don't want combined with anything, e.g. { 'gang' }.
Config.Ignore = {}

-- A player can only keep one job from each group, e.g. police and sheriff can't both be in the list.
Config.Exclusive = {
    -- { 'police', 'sheriff' },
}

-- Another script (a boss menu hiring, an admin /setjob, a job centre) gives the player a new job:
-- true = the old job stays in their list, false = it is replaced like without a multijob.
Config.KeepOldJob = true

-- When a job is set to the default job ('unemployed') by another script, that is a fire: the job leaves the list.
-- This also works for players who were fired while offline (checked when they log in).
Config.RemoveOnFire = true

---------------------------------------------------------------------------------------------------------------------
-- Switching
---------------------------------------------------------------------------------------------------------------------
Config.Switch = {
    Cooldown = 30,          -- seconds between two switches (0 = none)
    Duty = 'off',           -- after a switch: 'off' (off duty), 'on' (on duty) or 'keep' (same as before the switch)
    BlockWhenDead = true,   -- can't switch while dead or downed
    BlockInVehicle = false, -- can't switch while in a vehicle
}
-- More rules (cuffed, in jail, in a zone...) go in OpenServer.CanSwitch in open/server.lua.

-- Players can quit a job from the menu. Online bosses of that job get a message.
Config.Quit = {
    Enabled = true,
    NotifyBosses = true,
}

-- A "Go off work" button: switches to the default job ('unemployed') and keeps every job in the list.
Config.OffWork = true

---------------------------------------------------------------------------------------------------------------------
-- Find work (job centre): jobs anyone can take from the menu, without a boss or an admin.
---------------------------------------------------------------------------------------------------------------------
Config.JobCenter = {
    Enabled = true,
    SwitchOnTake = true, -- start working the job right away
    Jobs = {
        -- job = job name, grade = the rank they start at, icon = an icon name (see Config.Icons), text = short text
        { job = 'taxi', grade = 0, icon = 'car', text = 'Drive people around the city.' },
        { job = 'garbage', grade = 0, icon = 'truck', text = 'Empty the bins on your route.' },
        { job = 'fisherman', grade = 0, icon = 'fish', text = 'Catch fish and sell them at the docks.' },
        { job = 'lumberjack', grade = 0, icon = 'trees', text = 'Cut wood in the forest.' },
    },
}

---------------------------------------------------------------------------------------------------------------------
-- Opening the menu
---------------------------------------------------------------------------------------------------------------------
Config.Command = {
    Enabled = true,  -- false: only the tablet app and the OpenMenu export
    Name = 'jobs',
    Key = 'J',       -- default key (players can change it in Settings > Key Bindings > FiveM). '' = no key
}

-- The menu as an app on yecoyz_tablet. Ignored when yecoyz_tablet is not running.
Config.Tablet = {
    Enabled = true,
    Resource = 'yecoyz_tablet',
    AppId = 'yecoyz_multijob',
    Label = 'Jobs',              -- name under the icon (max 24 characters)
    Icon = 'briefcase',          -- a yecoyz_tablet icon name, or an image in this resource
    Color = '#29292f',
    InstalledByDefault = true,   -- false: players install it from the tablet's Apps app first
    Removable = true,            -- false: players can't remove it
}

---------------------------------------------------------------------------------------------------------------------
-- Other yecoyz scripts (each is optional and only used while it runs)
---------------------------------------------------------------------------------------------------------------------
-- yecoyz_duty: going on duty uses its shifts, and each job shows the hours worked this week.
Config.Duty = {
    Resource = 'yecoyz_duty',
    ShowHours = true,
    TabletApp = 'yecoyz_duty', -- its app id on the tablet (the "Shifts" button opens it there)
    Command = 'duty',          -- its menu command (the "Shifts" button runs it outside the tablet)
}

-- yecoyz_bossmenu: bosses get a button that opens the boss menu (or the Company app on the tablet).
Config.BossMenu = {
    Resource = 'yecoyz_bossmenu',
    Button = true,
    TabletApp = 'bossmenu', -- its app id on the tablet (Config.Tablet.AppId in yecoyz_bossmenu)
}

---------------------------------------------------------------------------------------------------------------------
-- Admin
---------------------------------------------------------------------------------------------------------------------
Config.Admin = {
    Permission = 'group.admin', -- ace, or the ESX group / QBCore permission
    Page = true,                -- an Admin page in the menu: see and change any online player's jobs
    Commands = true,            -- /addjob [id] [job] [grade], /removejob [id] [job], /checkjobs [id] (Qbox: only /checkjobs, qbx_core has the others)
}

-- Log switches, quits and admin changes through yecoyz_core (Discord webhook, see Config.Logs in yecoyz_core).
Config.Logs = true

-- Icons shown for jobs in the menu (lucide icon names). Jobs that aren't listed get 'briefcase'.
Config.Icons = {
    police = 'shield', sheriff = 'star', ambulance = 'heart-pulse', doctor = 'stethoscope', mechanic = 'wrench',
    taxi = 'car', garbage = 'truck', trucker = 'truck', fisherman = 'fish', lumberjack = 'trees', miner = 'pickaxe',
    realestate = 'house', cardealer = 'car', lawyer = 'scale', judge = 'gavel', reporter = 'newspaper',
    unemployed = 'coffee', firefighter = 'flame', pilot = 'plane', burgershot = 'utensils', bartender = 'wine',
}

-- Development bridge for testing (dev/request.json). Never turn on on a live server.
Config.DevBridge = false
