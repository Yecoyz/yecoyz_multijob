import { useEffect, useState } from 'react'
import { Briefcase, RefreshCw } from 'lucide-react'
import { useJobs } from './useJobs'
import { availablePages, Notice, PAGE_ICONS, PageView, type Page } from './Pages'
import { isBrowser } from './ui/nui/env'
import { useTranslation } from './ui/nui/i18n'
import { cx } from './ui/nui/cx'
import { Avatar } from './ui/components/Avatar/Avatar'
import { Badge } from './ui/components/Badge/Badge'
import { EmptyState } from './ui/components/EmptyState/EmptyState'
import { IconTile } from './ui/components/IconTile/IconTile'
import { StatusDot } from './ui/components/StatusDot/StatusDot'

// The yecoyz_tablet SDK (sdk/tablet.js), loaded from the tablet resource named in the address (#tablet=<resource>).
interface TabletSdk {
  ready(fn: (info: { visible: boolean }) => void): void
  on(action: string, fn: (data: unknown) => void): void
}

function tabletResource() {
  const name = window.location.hash.split('=')[1]
  return name && /^[\w-]+$/.test(name) ? name : 'yecoyz_tablet'
}

function loadSdk(): Promise<TabletSdk | null> {
  const w = window as unknown as { Tablet?: TabletSdk }
  if (w.Tablet) return Promise.resolve(w.Tablet)
  if (isBrowser) return Promise.resolve(null)
  return new Promise((resolve) => {
    const script = document.createElement('script')
    script.src = `https://cfx-nui-${tabletResource()}/sdk/tablet.js`
    script.onload = () => resolve(w.Tablet ?? null)
    script.onerror = () => resolve(null)
    document.head.appendChild(script)
  })
}

// The menu as a tablet app, laid out like the other yecoyz tablet apps (duty, boss menu): a side column with the
// app header, the player's card and the pages, and the page on the right. It loads again every time it is shown and
// whenever the server says something changed.
export default function TabletApp() {
  const { t } = useTranslation()
  const jobs = useJobs(true)
  const [page, setPage] = useState<Page>('jobs')

  useEffect(() => {
    let alive = true
    loadSdk().then((tablet) => {
      if (!alive) return
      if (!tablet) {
        void jobs.load() // browser preview
        return
      }
      tablet.ready((info) => {
        if (info.visible) void jobs.load()
      })
      tablet.on('visibility', (visible) => {
        if (visible) void jobs.load()
      })
      tablet.on('refresh', () => void jobs.load())
    })
    return () => {
      alive = false
    }
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  const data = jobs.data
  if (!data) {
    return (
      <div className="tablet-app tablet-app-center">
        <EmptyState icon={<RefreshCw size={20} />} text={t('ui_loading')} />
      </div>
    )
  }

  const pages = availablePages(jobs)
  const current = pages.includes(page) ? page : 'jobs'
  const { limits } = data
  const slots = limits.unlimited || limits.max <= 0 ? `${limits.used}` : `${limits.used} / ${limits.max}`
  const working = data.me.active !== data.defaultJob.job

  return (
    <div className="tablet-app">
      <div className="tablet-menu">
        <aside className="tablet-side">
          <header className="tablet-header">
            <IconTile>
              <Briefcase size={18} />
            </IconTile>
            <h1 className="title truncate">{t('ui_title')}</h1>
          </header>

          <section className="tablet-profile">
            <Avatar large online={working && data.me.onDuty} />
            <div className="tablet-profile-info">
              <h2 className="title truncate">{data.me.name}</h2>
              <div className="tablet-meta">
                <span className="label truncate">{working ? data.me.activeLabel : t('ui_off_work')}</span>
              </div>
              {working && data.me.usesDuty && (
                <div className="tablet-meta">
                  <StatusDot on={data.me.onDuty} />
                  <span className="label">{data.me.onDuty ? t('ui_on_duty') : t('ui_off_duty')}</span>
                </div>
              )}
            </div>
          </section>

          <nav className="tablet-nav">
            <span className="label">{t('ui_pages')}</span>
            {pages.map((id) => (
              <button key={id} type="button" className={cx('tablet-nav-item', current === id && 'active')} onClick={() => setPage(id)}>
                {PAGE_ICONS[id]}
                <span>{t(`ui_page_${id}`)}</span>
              </button>
            ))}
          </nav>

          <footer className="tablet-foot">
            <span className="label">{t('ui_slots')}</span>
            <Badge>{slots}</Badge>
          </footer>
        </aside>

        <main className="tablet-main">
          <header className="tablet-header">
            <h1 className="title">{t(`ui_page_${current}`)}</h1>
            <span className="label">{working ? data.me.activeLabel : t('ui_off_work')}</span>
          </header>
          <div className="tablet-content">
            <Notice jobs={jobs} />
            <PageView page={current} jobs={jobs} wide go={setPage} />
          </div>
        </main>
      </div>
    </div>
  )
}
