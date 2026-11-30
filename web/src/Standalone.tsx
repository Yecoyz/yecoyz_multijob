import { useEffect, useState } from 'react'
import { Briefcase } from 'lucide-react'
import { useJobs } from './useJobs'
import { availablePages, Notice, PAGE_ICONS, PageView, type Page } from './Pages'
import { fetchNui } from './ui/nui/fetchNui'
import { isBrowser } from './ui/nui/env'
import { useTranslation } from './ui/nui/i18n'
import { useKey } from './ui/nui/useKey'
import { useNuiEvent } from './ui/nui/useNuiEvent'
import { usePresence } from './ui/nui/usePresence'
import { Panel, PanelBody, PanelHeader } from './ui/components/Panel/Panel'
import { CloseButton } from './ui/components/IconButton/IconButton'
import { IconTile } from './ui/components/IconTile/IconTile'
import { Tabs } from './ui/components/Tabs/Tabs'

// The menu on its own (/jobs or the key): a panel in the middle of the screen.
export default function Standalone() {
  const { t } = useTranslation()
  const jobs = useJobs(false)
  const [visible, setVisible] = useState(isBrowser)
  const [shown, leaving] = usePresence(visible)
  const [page, setPage] = useState<Page>('jobs')

  useNuiEvent('open', () => {
    setPage('jobs')
    setVisible(true)
    void jobs.load()
  })
  useNuiEvent('close', () => setVisible(false))
  useNuiEvent('refresh', () => void jobs.load())
  useEffect(() => {
    if (isBrowser) void jobs.load()
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  const close = () => {
    setVisible(false)
    void fetchNui('close')
  }
  // Esc closes an open dialog first (the dialog listens itself), then the menu.
  useKey('Escape', () => !document.querySelector('.dialog-backdrop') && close(), visible)

  const pages = availablePages(jobs)
  const current = pages.includes(page) ? page : 'jobs'
  if (!shown) return null
  const limits = jobs.data?.limits
  const meta = limits && !limits.unlimited && limits.max > 0 ? `${limits.used} / ${limits.max}` : undefined

  return (
    <div className="ui-center">
      <Panel className={leaving ? 'mj-panel leaving' : 'mj-panel animate-pop'}>
        <PanelHeader
          large
          title={t('ui_title')}
          meta={meta}
          icon={
            <IconTile>
              <Briefcase size={18} />
            </IconTile>
          }
        >
          <CloseButton size="md" label={t('ui_close')} onClick={close} />
        </PanelHeader>
        {pages.length > 1 && <Tabs items={pages.map((id) => ({ id, label: t(`ui_page_${id}`), icon: PAGE_ICONS[id] }))} value={current} onChange={setPage} />}
        <PanelBody scroll className="mj-body">
          <Notice jobs={jobs} />
          {jobs.data && <PageView page={current} jobs={jobs} go={setPage} />}
        </PanelBody>
      </Panel>
    </div>
  )
}
