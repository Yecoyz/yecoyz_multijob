import { useEffect, useMemo, useState } from 'react'
import { ArrowLeft, Plus, RefreshCw, Trash2, Users } from 'lucide-react'
import { call, type AdminJob, type AdminLookup, type AdminPlayer, type Result } from '../api'
import type { Jobs } from '../useJobs'
import { useTranslation } from '../ui/nui/i18n'
import { cx } from '../ui/nui/cx'
import { Badge, Badges } from '../ui/components/Badge/Badge'
import { Button } from '../ui/components/Button/Button'
import { Chips } from '../ui/components/Chips/Chips'
import { IconButton } from '../ui/components/IconButton/IconButton'
import { List, ListGroup, ListItem } from '../ui/components/ListItem/ListItem'
import { SearchInput } from '../ui/components/Input/Input'
import { EmptyState } from '../ui/components/EmptyState/EmptyState'
import { SectionTitle } from '../ui/components/SectionTitle/SectionTitle'
import { Inset } from '../ui/components/Inset/Inset'

type Editing = { job: string; grade: number; adding: boolean }

// Admin: pick an online player, then see their jobs, change ranks, set the job they work, remove jobs or add new ones.
// Admins skip the job limit (it is for fixing things). Every call is checked for the permission on the server.
export default function Admin({ jobs, wide }: { jobs: Jobs; wide?: boolean }) {
  const { t } = useTranslation()
  const [players, setPlayers] = useState<AdminPlayer[]>([])
  const [allJobs, setAllJobs] = useState<AdminJob[]>([])
  const [filter, setFilter] = useState('')
  const [jobFilter, setJobFilter] = useState('')
  const [target, setTarget] = useState<AdminLookup | null>(null)
  const [editing, setEditing] = useState<Editing | null>(null)
  const [busy, setBusy] = useState(false)

  const loadPlayers = async () => {
    const res = await call<AdminPlayer[]>('admin:players')
    if (res.ok && res.data) setPlayers(res.data)
    else jobs.say(res.error ?? t('ui_error'))
  }

  useEffect(() => {
    void loadPlayers()
    void call<AdminJob[]>('admin:jobs').then((res) => res.ok && res.data && setAllJobs(res.data))
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  // Every change answers with the player's jobs as they are now.
  const apply = async (request: () => Promise<Result<AdminLookup>>) => {
    setBusy(true)
    const res = await request()
    setBusy(false)
    if (res.data) setTarget(res.data)
    if (!res.ok) jobs.say(res.error ?? t('ui_error'))
    else setEditing(null)
    return res.ok
  }

  const select = (source: number) => {
    setEditing(null)
    void apply(() => call<AdminLookup>('admin:lookup', source))
  }

  const shownPlayers = useMemo(() => {
    const q = filter.trim().toLowerCase()
    return players.filter((p) => !q || p.name.toLowerCase().includes(q) || String(p.source) === q)
  }, [players, filter])

  const heldJobs = new Set(target?.jobs.map((j) => j.job))
  const shownJobs = useMemo(() => {
    const q = jobFilter.trim().toLowerCase()
    return allJobs.filter((j) => !heldJobs.has(j.job) && (!q || j.label.toLowerCase().includes(q) || j.job.includes(q))).slice(0, 30)
  }, [allJobs, jobFilter, target]) // eslint-disable-line react-hooks/exhaustive-deps

  const gradeOptions = (job: string) =>
    (allJobs.find((j) => j.job === job)?.grades ?? []).map((g) => ({ value: String(g.grade), label: `${g.grade} · ${g.label}` }))

  const saveEditing = () => {
    if (!target || !editing) return
    const { job, grade, adding } = editing
    void apply(() => (adding ? call<AdminLookup>('admin:add', target.source, job, grade) : call<AdminLookup>('admin:setGrade', target.source, job, grade)))
  }

  const playerList = (
    <div className="mj-admin-col">
      <div className="mj-admin-search">
        <SearchInput value={filter} onChange={(e) => setFilter(e.target.value)} placeholder={t('ui_admin_search')} />
        <IconButton label={t('ui_refresh')} onClick={() => void loadPlayers()}>
          <RefreshCw size={14} />
        </IconButton>
      </div>
      <List className="mj-list">
        {shownPlayers.map((p) => (
          <ListItem
            key={p.source}
            compact
            active={target?.source === p.source}
            onClick={() => select(p.source)}
            leading={<span className="mj-id label num">{p.source}</span>}
            title={p.name}
            subtitle={<span className="label">{p.job}</span>}
          />
        ))}
      </List>
      {shownPlayers.length === 0 && <EmptyState icon={<Users size={18} />} text={t('ui_admin_no_players')} />}
    </div>
  )

  const editor = editing && (
    <Inset className="mj-admin-edit">
      <span className="label">{editing.adding ? t('ui_admin_pick_rank_new', allJobs.find((j) => j.job === editing.job)?.label ?? editing.job) : t('ui_admin_pick_rank')}</span>
      <Chips options={gradeOptions(editing.job)} value={String(editing.grade)} onChange={(v) => setEditing({ ...editing, grade: Number(v) })} />
      <div className="mj-row-actions">
        <Button variant="ghost" size="sm" onClick={() => setEditing(null)}>
          {t('ui_cancel')}
        </Button>
        <Button size="sm" disabled={busy} onClick={saveEditing}>
          {editing.adding ? t('ui_admin_add') : t('ui_save')}
        </Button>
      </div>
    </Inset>
  )

  const details = target && (
    <div className="mj-admin-col">
      <div className="mj-admin-head">
        {!wide && (
          <IconButton label={t('ui_back')} onClick={() => setTarget(null)}>
            <ArrowLeft size={14} />
          </IconButton>
        )}
        <div className="mj-current-title">
          <span className="label num">
            ID {target.source} · {target.identifier}
          </span>
          <h3 className="title truncate">{target.name}</h3>
        </div>
      </div>

      <ListGroup label={t('ui_your_jobs_admin')} count={target.jobs.length}>
        {target.jobs.length === 0 && <span className="body">{t('ui_admin_none')}</span>}
        <List className="mj-list">
          {target.jobs.map((j) => (
            <ListItem
              key={j.job}
              compact
              title={j.label}
              subtitle={
                <Badges>
                  <Badge>{j.gradeLabel}</Badge>
                  {j.active && <Badge tone="success">{t('ui_working')}</Badge>}
                </Badges>
              }
              trailing={
                <div className="mj-row-actions">
                  <IconButton label={t('ui_remove')} className="mj-danger-icon" disabled={busy} onClick={() => void apply(() => call<AdminLookup>('admin:remove', target.source, j.job))}>
                    <Trash2 size={14} />
                  </IconButton>
                  <Button variant="outline" size="sm" disabled={busy} onClick={() => setEditing({ job: j.job, grade: j.grade, adding: false })}>
                    {t('ui_rank')}
                  </Button>
                  {!j.active && (
                    <Button variant="outline" size="sm" disabled={busy} onClick={() => void apply(() => call<AdminLookup>('admin:switch', target.source, j.job))}>
                      {t('ui_work')}
                    </Button>
                  )}
                </div>
              }
            />
          ))}
        </List>
      </ListGroup>

      {editor}

      <SectionTitle>{t('ui_admin_add_job')}</SectionTitle>
      <SearchInput value={jobFilter} onChange={(e) => setJobFilter(e.target.value)} placeholder={t('ui_admin_job_search')} />
      <List className="mj-list">
        {shownJobs.map((j) => (
          <ListItem
            key={j.job}
            compact
            title={j.label}
            subtitle={<span className="label">{j.job}</span>}
            trailing={
              <IconButton label={t('ui_admin_add')} onClick={() => setEditing({ job: j.job, grade: j.grades[0]?.grade ?? 0, adding: true })}>
                <Plus size={14} />
              </IconButton>
            }
          />
        ))}
      </List>
    </div>
  )

  if (wide) {
    return (
      <div className="mj-admin mj-admin-wide">
        {playerList}
        {details ?? <EmptyState icon={<Users size={18} />} text={t('ui_admin_pick')} />}
      </div>
    )
  }
  return <div className={cx('mj-admin')}>{details ?? playerList}</div>
}
