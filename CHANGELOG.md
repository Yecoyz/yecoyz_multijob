# Changelog

## 1.0.0

First release.

- Keep several jobs (limit in `Config.MaxJobs`, no limit for admins) and switch between them with your rank kept.
- Duty for the job you work, through yecoyz_duty when it runs (shifts saved to the right job) or the framework.
- Go off work without losing a job, quit a job (bosses get a message), and Find work: jobs anyone can take.
- Keeps in step with other scripts: hires add a job, fires remove it, promotions follow, also for players who were offline (they get a message when they log in).
- Qbox: keeps qbx_core's own job list the same as its own, both ways (qbx_management hires, fires and promotions included).
- Exclusive job groups, ignored jobs, switch cooldown and checks, hooks in `open/`.
- Admin page and `/addjob`, `/removejob`, `/checkjobs` (on Qbox, qbx_core's own `/addjob` and `/removejob`).
- Standalone menu (`/jobs`, key J) and a Jobs app for yecoyz_tablet.
- Exports and events for boss menus and other scripts.
