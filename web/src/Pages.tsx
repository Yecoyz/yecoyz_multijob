import type { ReactNode } from 'react'
import { BriefcaseBusiness, Search, ShieldCheck } from 'lucide-react'
import type { Jobs } from './useJobs'
import MyJobs from './pages/MyJobs'
import FindWork from './pages/FindWork'
import Admin from './pages/Admin'

export type Page = 'jobs' | 'work' | 'admin'

export const PAGE_ICONS: Record<Page, ReactNode> = {
  jobs: <BriefcaseBusiness size={15} />,
  work: <Search size={15} />,
  admin: <ShieldCheck size={15} />,
}

// The pages the player can see (Find work and Admin come and go with the config and the permission).
export function availablePages(jobs: Jobs): Page[] {
  const pages: Page[] = ['jobs']
  if (jobs.data?.features.jobCenter) pages.push('work')
  if (jobs.data?.features.admin) pages.push('admin')
  return pages
}

export function PageView({ page, jobs, wide, go }: { page: Page; jobs: Jobs; wide?: boolean; go: (page: Page) => void }) {
  if (page === 'work') return <FindWork jobs={jobs} wide={wide} onTaken={() => go('jobs')} />
  if (page === 'admin') return <Admin jobs={jobs} wide={wide} />
  return <MyJobs jobs={jobs} wide={wide} onFindWork={() => go('work')} />
}

// A message from the server (an error), shown on top of the page for a few seconds.
export function Notice({ jobs }: { jobs: Jobs }) {
  if (!jobs.notice) return null
  return (
    <button type="button" className="mj-notice" onClick={jobs.clearNotice}>
      {jobs.notice}
    </button>
  )
}
