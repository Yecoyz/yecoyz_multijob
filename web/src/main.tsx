import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './ui/styles/index.css'
import './app.css'
import Standalone from './Standalone'
import TabletApp from './TabletApp'
import { TranslationProvider } from './ui/nui/i18n'
import { isBrowser } from './ui/nui/env'
import { fetchNui } from './ui/nui/fetchNui'
import en from '../../locales/en.json'
import { installMocks } from './mock'

// The same page is the standalone menu (the NUI page) and the yecoyz_tablet app (#tablet=<tablet resource>, shown in
// the tablet's frame, see client/tablet.lua).
const isTablet = window.location.hash.startsWith('#tablet')

// Sample data only in a normal browser (npm run dev). ?tablet shows the tablet layout there.
if (isBrowser) installMocks()
const tabletPreview = isBrowser && new URLSearchParams(window.location.search).has('tablet')

// Dev bridge (client/dev.lua, MJ.probe / MJ.click): reports what the page shows (game screenshots don't include the
// NUI) and clicks a button by its text. Only the dev bridge sends these messages.
window.addEventListener('message', (event: MessageEvent<{ action?: string; data?: { selector?: string; text?: string } }>) => {
  const { action, data } = event.data ?? {}
  if (action === 'probe') {
    const root = document.querySelector(data?.selector || '#root') as HTMLElement | null
    const box = root?.getBoundingClientRect()
    void fetchNui('probe', {
      text: root?.innerText ?? '',
      buttons: document.querySelectorAll('button').length,
      rect: box && { x: Math.round(box.x), y: Math.round(box.y), w: Math.round(box.width), h: Math.round(box.height) },
      screen: { w: window.innerWidth, h: window.innerHeight },
    })
  } else if (action === 'click') {
    const all = Array.from(document.querySelectorAll<HTMLElement>(data?.selector || 'button'))
    all.find((el) => !data?.text || el.innerText.trim().toLowerCase() === data.text.toLowerCase())?.click()
  }
})

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <TranslationProvider fallback={en as Record<string, string>}>{isTablet || tabletPreview ? <TabletApp /> : <Standalone />}</TranslationProvider>
  </StrictMode>,
)
