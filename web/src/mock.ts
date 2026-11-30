// Browser preview (npm run dev): a small fake server so every page and button can be tried without the game.
import type { AdminJob, AdminLookup, Job, Overview } from './api'
import { mockNui } from './ui/nui/fetchNui'

const job = (j: Partial<Job> & { job: string; label: string }): Job => ({
  icon: 'briefcase', grade: 0, gradeLabel: 'Recruit', salary: 100, isBoss: false, active: false, missing: false, kept: true,
  online: 2, onDuty: 1, hours: 0, lastActive: 0, ...j,
})

const state: Overview = {
  me: { name: 'Alex Morgan', active: 'police', activeLabel: 'LSPD', onDuty: true, usesDuty: true },
  jobs: [
    job({ job: 'police', label: 'LSPD', icon: 'shield', grade: 3, gradeLabel: 'Sergeant', salary: 850, active: true, online: 6, onDuty: 4, hours: 41400 }),
    job({ job: 'mechanic', label: 'Bennys', icon: 'wrench', grade: 4, gradeLabel: 'Owner', salary: 600, isBoss: true, online: 2, onDuty: 1, hours: 9000 }),
  ],
  limits: { used: 2, max: 3, unlimited: false },
  cooldown: 0,
  defaultJob: { job: 'unemployed', label: 'Unemployed' },
  features: { quit: true, offWork: true, jobCenter: true, bossMenu: true, hours: true, admin: true },
  center: [
    { job: 'taxi', label: 'Downtown Cab Co.', icon: 'car', text: 'Drive people around the city.', gradeLabel: 'Driver', salary: 150, held: false },
    { job: 'garbage', label: 'Garbage', icon: 'truck', text: 'Empty the bins on your route.', gradeLabel: 'Worker', salary: 120, held: false },
    { job: 'fisherman', label: 'Fisherman', icon: 'fish', text: 'Catch fish and sell them at the docks.', gradeLabel: 'Fisher', salary: 90, held: false },
  ],
}

const refreshCenter = () => {
  const full = !state.limits.unlimited && state.limits.max > 0 && state.limits.used >= state.limits.max
  for (const c of state.center) {
    c.held = state.jobs.some((j) => j.job === c.job)
    c.blocked = full && !c.held ? 'You already have as many jobs as you can keep.' : undefined
  }
}

const setActive = (name: string) => {
  for (const j of state.jobs) j.active = j.job === name
  const active = state.jobs.find((j) => j.active)
  state.me.active = name
  state.me.activeLabel = active?.label ?? state.defaultJob.label
  state.me.onDuty = false
  state.me.usesDuty = !!active
  state.cooldown = 30
}

const ok = () => ({ ok: true, data: JSON.parse(JSON.stringify(state)) as Overview })

const adminJobs: AdminJob[] = [
  { job: 'ambulance', label: 'EMS', grades: [{ grade: 0, label: 'Trainee' }, { grade: 1, label: 'Paramedic' }, { grade: 2, label: 'Doctor' }] },
  { job: 'mechanic', label: 'Bennys', grades: [{ grade: 0, label: 'Recruit' }, { grade: 4, label: 'Owner' }] },
  { job: 'police', label: 'LSPD', grades: [{ grade: 0, label: 'Cadet' }, { grade: 3, label: 'Sergeant' }, { grade: 6, label: 'Chief' }] },
  { job: 'taxi', label: 'Downtown Cab Co.', grades: [{ grade: 0, label: 'Driver' }] },
]

const lookup = (): AdminLookup => ({
  source: 1, name: state.me.name, identifier: 'char1:abc123', active: state.me.active, activeLabel: state.me.activeLabel, max: 3,
  jobs: state.jobs.map((j) => ({ job: j.job, label: j.label, grade: j.grade, gradeLabel: j.gradeLabel, active: j.active })),
})

const handlers: Record<string, (...args: never[]) => unknown> = {
  get: () => ok(),
  switch: (name: string) => (setActive(name), ok()),
  offWork: () => (setActive(state.defaultJob.job), ok()),
  duty: (on: boolean) => ((state.me.onDuty = on), ok()),
  quit: (name: string) => {
    if (state.me.active === name) setActive(state.defaultJob.job)
    state.jobs = state.jobs.filter((j) => j.job !== name)
    state.limits.used = state.jobs.length
    refreshCenter()
    return ok()
  },
  take: (name: string) => {
    const c = state.center.find((x) => x.job === name)
    if (!c) return { ok: false, error: 'Unknown job.' }
    state.jobs.push(job({ job: c.job, label: c.label, icon: c.icon, gradeLabel: c.gradeLabel, salary: c.salary, online: 1, onDuty: 0 }))
    state.limits.used = state.jobs.length
    setActive(c.job)
    refreshCenter()
    return ok()
  },
  'admin:players': () => ({ ok: true, data: [{ source: 1, name: state.me.name, job: state.me.activeLabel }, { source: 7, name: 'Sam Rivera', job: 'EMS' }] }),
  'admin:jobs': () => ({ ok: true, data: adminJobs }),
  'admin:lookup': () => ({ ok: true, data: lookup() }),
  'admin:add': () => ({ ok: true, data: lookup() }),
  'admin:remove': () => ({ ok: true, data: lookup() }),
  'admin:setGrade': () => ({ ok: true, data: lookup() }),
  'admin:switch': () => ({ ok: true, data: lookup() }),
}

export function installMocks() {
  refreshCenter()
  mockNui('call', (data) => {
    const { name, args = [] } = data as { name: string; args?: unknown[] }
    const fn = handlers[name] as ((...a: unknown[]) => unknown) | undefined
    return fn ? fn(...args) : { ok: false, error: `No mock for ${name}` }
  })
  mockNui('links', () => ({ shifts: true }))
}
