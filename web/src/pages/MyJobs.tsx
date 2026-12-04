import { useEffect, useState } from 'react'
import { Building2, CalendarClock, Coffee, LogOut, Search } from 'lucide-react'
import { call, type Job } from '../api'
import type { Jobs } from '../useJobs'
import { JobIcon } from '../JobIcon'
import { fetchNui } from '../ui/nui/fetchNui'
import { useTranslation } from '../ui/nui/i18n'
import { useNow } from '../ui/nui/useNow'
import { usePresence } from '../ui/nui/usePresence'
import { formatDuration, formatMoney } from '../ui/nui/format'
import { cx } from '../ui/nui/cx'
import { Badge, Badges } from '../ui/components/Badge/Badge'
import { Button } from '../ui/components/Button/Button'
import { IconButton } from '../ui/components/IconButton/IconButton'
import { IconTile } from '../ui/components/IconTile/IconTile'
import { List, ListGroup, ListItem } from '../ui/components/ListItem/ListItem'
import { StatGrid } from '../ui/components/Stat/Stat'
import { StatusDot } from '../ui/components/StatusDot/StatusDot'
import { EmptyState } from '../ui/components/EmptyState/EmptyState'
import { ConfirmDialog } from '../ui/components/Dialog/Dialog'

// The job the player works now (with duty and links to the boss menu and shifts), the other jobs they keep with a
// switch button each, and going off work.
export default function MyJobs({ jobs, wide, onFindWork }: { jobs: Jobs; wide?: boolean; onFindWork?: () => void }) {
  const { t } = useTranslation()
  const { data, busy, run, links, tablet } = jobs
  const [quitting, setQuitting] = useState<Job | null>(null)
  const [dialog, leaving] = usePresence(quitting)

  // The cooldown counts down locally from the server's number.
  const [readyAt, setReadyAt] = useState(0)
  useEffect(() => {
    if (data) setReadyAt(Math.floor(Date.now() / 1000) + data.cooldown)
  }, [data])
  // useNow only ticks while a cooldown runs, so its time can be old: an update without a cooldown (duty, a take) would
  // otherwise read as one and lock the buttons.
  const now = useNow(readyAt > Math.floor(Date.now() / 1000))
  const cooldown = Math.max(0, readyAt - Math.max(now, Math.floor(Date.now() / 1000)))

  if (!data) return null
  const current = data.jobs.find((j) => j.active)
  const others = data.jobs.filter((j) => !j.active)
  const offWork = data.me.active === data.defaultJob.job

  const switchTo = (job: string) => run(() => call('switch', job))
  const quit = async () => {
    if (!quitting) return
    const ok = await run(() => call('quit', quitting.job))
    if (ok) setQuitting(null)
  }

  return (
    <div className={cx('mj-page', wide && 'mj-wide')}>
      {current ? (
        <section className="mj-current inset">
          <div className="mj-current-head">
            <IconTile>
              <JobIcon name={current.icon} size={20} />
            </IconTile>
            <div className="mj-current-title">
              <span className="label">{t('ui_working_now')}</span>
              <h3 className="title truncate">{current.label}</h3>
            </div>
            <div className="mj-duty">
              <StatusDot on={data.me.onDuty} />
              <span className="label">{data.me.onDuty ? t('ui_on_duty') : t('ui_off_duty')}</span>
            </div>
          </div>
          <Badges>
            <Badge>{current.gradeLabel}</Badge>
            {current.isBoss && <Badge tone="accent">{t('ui_boss')}</Badge>}
          </Badges>
          <StatGrid
            items={[
              { label: t('ui_online'), value: current.online },
              { label: t('ui_on_duty'), value: current.onDuty },
              ...(data.features.hours ? [{ label: t('ui_this_week'), value: formatDuration(current.hours) }] : []),
              { label: t('ui_salary'), value: formatMoney(current.salary), accent: true },
            ]}
          />
          {(data.me.usesDuty || (data.features.offWork && !offWork)) && (
            <div className="mj-main-actions">
              {data.me.usesDuty && (
                <Button variant={data.me.onDuty ? 'ghost' : 'primary'} disabled={busy} onClick={() => run(() => call('duty', !data.me.onDuty))}>
                  {data.me.onDuty ? t('ui_go_off_duty') : t('ui_go_on_duty')}
                </Button>
              )}
              {data.features.offWork && !offWork && (
                <Button variant="ghost" disabled={busy || cooldown > 0} onClick={() => run(() => call('offWork'))}>
                  <Coffee size={14} />
                  {t('ui_go_off_work')}
                </Button>
              )}
            </div>
          )}
          {(data.features.bossMenu || links.shifts || (data.features.quit && current.kept)) && (
            <div className="mj-actions">
              {data.features.bossMenu && (
                <Button variant="outline" size="sm" onClick={() => void fetchNui('openBossMenu', { tablet })}>
                  <Building2 size={14} />
                  {t('ui_company')}
                </Button>
              )}
              {links.shifts && (
                <Button variant="outline" size="sm" onClick={() => void fetchNui('openShifts', { tablet })}>
                  <CalendarClock size={14} />
                  {t('ui_shifts')}
                </Button>
              )}
              {data.features.quit && current.kept && (
                <IconButton label={t('ui_quit')} className="mj-danger-icon mj-quit" onClick={() => setQuitting(current)} disabled={busy}>
                  <LogOut size={15} />
                </IconButton>
              )}
            </div>
          )}
        </section>
      ) : (
        <section className="mj-current inset">
          <div className="mj-current-head">
            <IconTile muted>
              <Coffee size={20} />
            </IconTile>
            <div className="mj-current-title">
              <span className="label">{t('ui_working_now')}</span>
              <h3 className="title truncate">{offWork ? t('ui_off_work') : data.me.activeLabel}</h3>
            </div>
          </div>
          <p className="body">{others.length > 0 ? t('ui_off_work_text') : t('ui_no_jobs_text')}</p>
        </section>
      )}

      <ListGroup label={t('ui_your_jobs')} count={others.length}>
        {others.length === 0 ? (
          <EmptyState
            icon={<Search size={18} />}
            text={data.jobs.length === 0 ? t('ui_no_jobs') : t('ui_no_other_jobs')}
            action={
              data.features.jobCenter && onFindWork ? (
                <Button variant="outline" size="sm" onClick={onFindWork}>
                  {t('ui_find_work')}
                </Button>
              ) : undefined
            }
          />
        ) : (
          <List className="mj-list">
            {others.map((job) => (
              <ListItem
                key={job.job}
                dimmed={job.missing}
                leading={
                  <IconTile muted>
                    <JobIcon name={job.icon} />
                  </IconTile>
                }
                title={job.label}
                subtitle={
                  <div className="mj-row-sub">
                    <Badges>
                      <Badge>{job.gradeLabel}</Badge>
                      {job.isBoss && <Badge tone="accent">{t('ui_boss')}</Badge>}
                    </Badges>
                    <span className="label num">
                      {[formatMoney(job.salary), `${job.online} ${t('ui_online_short')}`, data.features.hours && job.hours > 0 ? formatDuration(job.hours) : null]
                        .filter(Boolean)
                        .join(' · ')}
                    </span>
                  </div>
                }
                trailing={
                  <div className="mj-row-actions">
                    {data.features.quit && (
                      <IconButton label={t('ui_quit')} className="mj-danger-icon" onClick={() => setQuitting(job)} disabled={busy}>
                        <LogOut size={15} />
                      </IconButton>
                    )}
                    <Button variant="outline" size="sm" disabled={busy || cooldown > 0 || job.missing} onClick={() => switchTo(job.job)}>
                      {t('ui_work')}
                    </Button>
                  </div>
                }
              />
            ))}
          </List>
        )}
      </ListGroup>

      {cooldown > 0 && (
        <div className="mj-foot">
          <span className="label num">{t('ui_cooldown', cooldown)}</span>
        </div>
      )}

      {dialog && (
        <ConfirmDialog
          tone="danger"
          leaving={leaving}
          busy={busy}
          title={t('ui_quit_title')}
          text={t('ui_quit_text', dialog.label)}
          note={dialog.active ? t('ui_quit_note_active') : undefined}
          confirmLabel={t('ui_quit')}
          cancelLabel={t('ui_cancel')}
          onConfirm={quit}
          onCancel={() => setQuitting(null)}
        />
      )}
    </div>
  )
}
