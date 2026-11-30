import { useCallback, useEffect, useRef, useState } from 'react'
import { call, type Overview, type Result } from './api'
import { fetchNui } from './ui/nui/fetchNui'
import { useTranslation } from './ui/nui/i18n'

export interface Links {
  shifts?: boolean
}

export interface Jobs {
  data: Overview | null
  links: Links
  busy: boolean
  notice: string | null
  clearNotice: () => void
  say: (text: string) => void
  load: () => Promise<void>
  // Runs a server request; the answer carries the new overview. Returns whether it went through.
  run: (request: () => Promise<Result>) => Promise<boolean>
  tablet: boolean
}

// The overview the menu shows, loaded from the server and loaded again whenever the server says something changed.
export function useJobs(tablet: boolean): Jobs {
  const { t } = useTranslation()
  const [data, setData] = useState<Overview | null>(null)
  const [links, setLinks] = useState<Links>({})
  const [busy, setBusy] = useState(false)
  const [notice, setNotice] = useState<string | null>(null)
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined)

  const showNotice = useCallback((text: string) => {
    setNotice(text)
    clearTimeout(timer.current)
    timer.current = setTimeout(() => setNotice(null), 5000)
  }, [])

  const load = useCallback(async () => {
    const [res, linkRes] = await Promise.all([call('get'), fetchNui<Links>('links', { tablet }).catch(() => ({}))])
    if (res.ok && res.data) setData(res.data)
    else showNotice(res.error ?? t('ui_error'))
    setLinks(linkRes ?? {})
  }, [tablet, showNotice, t])

  const run = useCallback(
    async (request: () => Promise<Result>) => {
      setBusy(true)
      const res = await request()
      setBusy(false)
      if (res.data) setData(res.data)
      if (!res.ok) showNotice(res.error ?? t('ui_error'))
      return res.ok
    },
    [showNotice, t],
  )

  useEffect(() => () => clearTimeout(timer.current), [])

  return { data, links, busy, notice, clearNotice: () => setNotice(null), say: showNotice, load, run, tablet }
}
