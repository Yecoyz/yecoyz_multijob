# Yecoyz Multijob – Free FiveM Multijob Script (ESX / QBCore / Qbox)

**Yecoyz Multijob** is a free, open-source **FiveM multijob script** for **ESX, QBCore and Qbox**. Players keep several jobs, switch between them, go on and off duty, quit a job or find new work. It runs from its own menu (`/jobs`) or as an app on [yecoyz_tablet](https://github.com/Yecoyz/yecoyz_tablet). It works next to any boss menu: hires, fires and promotions made by other scripts are picked up by themselves, even when they happen while the player is offline.

It is part of the yecoyz job set: it also works alone, and it plugs into [yecoyz_duty](https://github.com/Yecoyz/yecoyz_duty) (shifts and hours per job), [yecoyz_bossmenu](https://yecoyz.com) (a Company button for bosses, and staff lists that include second jobs) and yecoyz_tablet when they run.

## Quick start

1. Install the dependencies: [oxmysql](https://github.com/overextended/oxmysql) and [yecoyz_core](https://github.com/Yecoyz/yecoyz_core).
2. Put `yecoyz_multijob` in your `resources` folder. Don't rename the folder.
3. Add it to your `server.cfg` after the dependencies and your framework:

```cfg
ensure oxmysql
ensure yecoyz_core
ensure yecoyz_duty        # optional
ensure yecoyz_tablet      # optional
ensure yecoyz_bossmenu    # optional
ensure yecoyz_multijob
```

4. On **Qbox**, also let Qbox's own job list hold as many jobs as this script keeps (see [Qbox](#qbox)):

```cfg
set qbx:max_jobs_per_player 3
```

5. Start the server. The database tables are made on the first start. Open the menu with `/jobs` or **J**.

## Requirements

| Resource | Required |
| --- | --- |
| ESX, QBCore or Qbox | Yes (through yecoyz_core) |
| yecoyz_core | Yes (1.6.0 or newer) |
| oxmysql | Yes |
| yecoyz_duty | No: shifts and hours per job |
| yecoyz_tablet | No: the Jobs app |
| yecoyz_bossmenu | No: Company button, second jobs in staff lists |

## Features

- **Keep several jobs.** The job you work now plus the others you keep, up to `Config.MaxJobs` (3 by default). Admins (or any permission you set) have no limit.
- **Switch in one click.** Your rank in each job is kept. A short cooldown stops switch spam, and you can't switch while dead (or in a vehicle, if you want). More rules, like cuffed or in jail, go in `open/server.lua`.
- **Duty in the same place.** Go on or off duty for the job you work. With yecoyz_duty the shift is saved to the right job, and switching job closes the shift first, so hours never move between jobs. After a switch you are off duty (or on duty, or the same as before: `Config.Switch.Duty`).
- **Go off work.** Become unemployed for a while without losing any job.
- **Quit a job.** With a confirmation. The online bosses of that job get a message.
- **Find work.** A list of jobs anyone can take (taxi, garbage...), with a short text, rank and salary. No boss or admin needed.
- **Live numbers per job.** Rank, salary, colleagues online and on duty, and hours worked this week (with yecoyz_duty).
- **Works next to any boss menu.** When another script hires the player, the new job is added and the old one is kept. When a script sets them to unemployed (a fire), that job leaves the list. Promotions and demotions follow. Players fired while offline lose the job on their next login.
- **Rules.** Exclusive groups (police and sheriff can't both be kept), jobs that are never kept (`Config.Ignore`), the limit, and a check when a rank was deleted: the player gets the closest rank below.
- **Admin page.** Pick an online player, see their jobs, add a job at any rank, change ranks, set the job they work, remove jobs. Also `/addjob`, `/removejob` and `/checkjobs`.
- **Tablet app.** The same menu as a Jobs app on yecoyz_tablet, laid out like the Duty and Company apps. It updates by itself when something changes, and links to the Duty and Company apps.
- **Logs** through yecoyz_core's logs (Discord webhook).
- English and Swedish texts, easy to translate (`locales/`).

## Commands

| Command | Who | |
| --- | --- | --- |
| `/jobs` (key **J**) | Everyone | Opens the menu. Change it in `Config.Command`; players can rebind the key in Settings > Key Bindings > FiveM |
| `/addjob [id] [job] [rank]` | Admins | Gives a player a job (skips the limit) |
| `/removejob [id] [job]` | Admins | Takes a job away |
| `/checkjobs [id]` | Admins | Shows a player's jobs |

On Qbox, `/addjob` and `/removejob` are qbx_core's own commands; this script follows them through Qbox's job list.

## Config

Everything is in `config.lua`, with a comment on each line: the limit, who has no limit, exclusive groups, ignored jobs, how outside changes are read (`KeepOldJob`, `RemoveOnFire`), switching (cooldown, duty, dead, vehicle), quitting, going off work, Find work, the command and key, the tablet app, yecoyz_duty and yecoyz_bossmenu, admin and job icons.

Hooks for your server are in `open/server.lua` (who may switch job or take a job from Find work) and `open/client.lua` (when the menu may open, hiding your HUD).

## How it keeps jobs

The framework job is always the job the player works now; this script never changes how your framework stores jobs. It keeps its own list of every job a player has (`yecoyz_multijob_jobs`), and per character the job they had when they left (`yecoyz_multijob_players`), which is how changes made while they were offline are found.

### Qbox

Qbox keeps a job list of its own (`player_groups`), which qbx_management and other Qbox scripts use. This script keeps it the same as its own list:

- Jobs kept here are added to Qbox's list, and quits, removals and rank changes reach it too. Switching job or going off work only changes the job the player works, so Qbox's list stays whole.
- Hires, fires and promotions made through Qbox (qbx_management, `/addjob`, `/removejob`) are picked up right away, or on the next login when the player was offline. Jobs a player already had in Qbox's list are taken in the first time they log in.

Qbox lists at most `qbx:max_jobs_per_player` jobs per player, and that is 1 by default. Set it to at least `Config.MaxJobs`, or the server console says so on start. With a lower number nothing breaks and no job is lost: the jobs that don't fit are still kept and work here, only Qbox's list (and qbx_management) shows just the job the player works.

## For other scripts

A `target` is an online player's server id or a character identifier (online or offline).

```lua
-- server
exports.yecoyz_multijob:GetJobs(target)                -- { { job, grade, active } }
exports.yecoyz_multijob:HasJob(target, 'police', 2)    -- keeps the job (working it now or not), at grade 2 or higher
exports.yecoyz_multijob:CanAddJob(target, 'police')    -- true, or false and 'full' / 'exclusive' / 'held' / 'ignored'
exports.yecoyz_multijob:AddJob(target, 'police', 0)    -- added; they keep working their current job
exports.yecoyz_multijob:RemoveJob(target, 'police')    -- gone; unemployed if it was the job they worked
exports.yecoyz_multijob:SetJobGrade(target, 'police', 3)
exports.yecoyz_multijob:SwitchJob(source, 'police')    -- no cooldown or checks
exports.yecoyz_multijob:GetJobMembers('police')        -- everyone keeping the job: { identifier, grade, name, active, source }
exports.yecoyz_multijob:RemapGrades('police', { [3] = 2, [4] = 3 }) -- after renumbering ranks
exports.yecoyz_multijob:GetMaxJobs(source)
exports.yecoyz_multijob:OpenMenu(source)

-- client
exports.yecoyz_multijob:OpenMenu()
exports.yecoyz_multijob:CloseMenu()
exports.yecoyz_multijob:IsOpen()
```

Server events:

```lua
AddEventHandler('yecoyz_multijob:server:jobAdded', function(identifier, job, grade, source) end)
AddEventHandler('yecoyz_multijob:server:jobRemoved', function(identifier, job, source, why) end) -- why: fired, quit, admin, removed, replaced
AddEventHandler('yecoyz_multijob:server:jobSwitched', function(source, fromJob, toJob) end)
```

### Using it from a boss menu

Your boss menu keeps working without changes: hires, fires and promotions are picked up. For the best result:

- Call `CanAddJob(target, job)` before hiring, so a player with a full list gets a clear message.
- List staff with `GetJobMembers(job)` too, so people who keep the job but work another one right now still show up.
- For a member who works another job right now, fire with `RemoveJob` and promote with `SetJobGrade`. Setting their framework job would switch them away from the job they work.
- After renumbering or swapping ranks, call `RemapGrades(job, map)`.

yecoyz_bossmenu 1.0.8 and newer does all of this when this script runs.

## Development

- UI: `web/` (React + Vite). `npm install`, then `npm run dev` for a browser preview with sample data (`?tablet` shows the tablet layout). `npm run build` before committing.
- Tests: `node tests/run.cjs` checks every Lua file, the NUI call whitelist, the manifest files and the server logic against a mocked yecoyz_core.
- Release zip: `node tools/package.mjs` (leaves out dev tools, tests and the UI source).

<p align="center">
  <a href="https://discord.com/invite/s2NSxrDnNY" target="_blank">
    <img src="https://img.shields.io/badge/💬 Discord-5865F2?style=for-the-badge&logo=discord&logoColor=white" />
  </a>
  <a href="https://ko-fi.com/yecoyz" target="_blank">
    <img src="https://img.shields.io/badge/☕ Support Me-FF5E5B?style=for-the-badge&logo=kofi&logoColor=white" />
  </a>
</p>

## License

Free to use and modify on your own server under the [Yecoyz Attribution License](LICENSE). If you share, re-upload or include this script in anything, with or without changes, keep the license and credit **Yecoyz** as the original author.
