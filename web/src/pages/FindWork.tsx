import { Search } from 'lucide-react'
import { call } from '../api'
import type { Jobs } from '../useJobs'
import { JobIcon } from '../JobIcon'
import { useTranslation } from '../ui/nui/i18n'
import { formatMoney } from '../ui/nui/format'
import { cx } from '../ui/nui/cx'
import { Badge, Badges } from '../ui/components/Badge/Badge'
import { Button } from '../ui/components/Button/Button'
import { IconTile } from '../ui/components/IconTile/IconTile'
import { List, ListItem } from '../ui/components/ListItem/ListItem'
import { EmptyState } from '../ui/components/EmptyState/EmptyState'

// Find work: jobs anyone can take (Config.JobCenter), without a boss or an admin.
export default function FindWork({ jobs, wide, onTaken }: { jobs: Jobs; wide?: boolean; onTaken?: () => void }) {
  const { t } = useTranslation()
  const { data, busy, run } = jobs
  if (!data) return null

  const take = async (job: string) => {
    const ok = await run(() => call('take', job))
    if (ok) onTaken?.()
  }

  if (data.center.length === 0) return <EmptyState icon={<Search size={18} />} text={t('ui_no_center')} />

  return (
    <div className={cx('mj-page', wide && 'mj-wide')}>
      <p className="body">{t('ui_center_text')}</p>
      <List className="mj-list">
        {data.center.map((job) => (
          <ListItem
            key={job.job}
            dimmed={!!job.blocked && !job.held}
            leading={
              <IconTile muted>
                <JobIcon name={job.icon} />
              </IconTile>
            }
            title={job.label}
            subtitle={
              <div className="mj-center-sub">
                {job.text && <span className="mj-center-text">{job.text}</span>}
                <Badges>
                  {job.gradeLabel && <Badge>{job.gradeLabel}</Badge>}
                  <span className="label num">{formatMoney(job.salary)}</span>
                </Badges>
                {job.blocked && !job.held && <span className="mj-center-blocked">{job.blocked}</span>}
              </div>
            }
            trailing={
              job.held ? (
                <Badge tone="success">{t('ui_yours')}</Badge>
              ) : (
                <Button variant="outline" size="sm" disabled={busy || !!job.blocked} onClick={() => void take(job.job)}>
                  {t('ui_take')}
                </Button>
              )
            }
          />
        ))}
      </List>
    </div>
  )
}
