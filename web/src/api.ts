import { fetchNui } from './ui/nui/fetchNui'

export interface Job {
  job: string
  label: string
  icon: string
  grade: number
  gradeLabel: string
  salary: number
  isBoss: boolean
  active: boolean
  missing: boolean
  kept: boolean
  online: number
  onDuty: number
  hours: number
  lastActive: number
}

export interface CenterJob {
  job: string
  label: string
  icon: string
  text: string
  gradeLabel: string
  salary: number
  held: boolean
  blocked?: string
}

export interface Overview {
  me: { name: string; active: string; activeLabel: string; onDuty: boolean; usesDuty: boolean }
  jobs: Job[]
  limits: { used: number; max: number; unlimited: boolean }
  cooldown: number
  defaultJob: { job: string; label: string }
  features: { quit: boolean; offWork: boolean; jobCenter: boolean; bossMenu: boolean; hours: boolean; admin: boolean }
  center: CenterJob[]
}

export interface Result<T = Overview> {
  ok: boolean
  error?: string
  data?: T
}

export interface AdminPlayer {
  source: number
  name: string
  job: string
}

export interface AdminJob {
  job: string
  label: string
  grades: { grade: number; label: string }[]
}

export interface AdminLookup {
  source: number
  name: string
  identifier: string
  active: string
  activeLabel: string
  jobs: { job: string; label: string; grade: number; gradeLabel: string; active: boolean }[]
  max: number
}

// Every server request goes through the 'call' NUI callback; client/nui.lua only lets these names through.
export function call<T = Overview>(name: string, ...args: unknown[]): Promise<Result<T>> {
  return fetchNui<Result<T>>('call', { name, args }).catch(() => ({ ok: false }) as Result<T>)
}
