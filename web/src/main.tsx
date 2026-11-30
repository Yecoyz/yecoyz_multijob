import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './ui/styles/index.css'
import './app.css'
import Standalone from './Standalone'
import TabletApp from './TabletApp'
import { TranslationProvider } from './ui/nui/i18n'
import { isBrowser } from './ui/nui/env'
import en from '../../locales/en.json'
import { installMocks } from './mock'

// The same page is the standalone menu (the NUI page) and the yecoyz_tablet app (#tablet=<tablet resource>, shown in
// the tablet's frame, see client/tablet.lua).
const isTablet = window.location.hash.startsWith('#tablet')

// Sample data only in a normal browser (npm run dev). ?tablet shows the tablet layout there.
if (isBrowser) installMocks()
const tabletPreview = isBrowser && new URLSearchParams(window.location.search).has('tablet')

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <TranslationProvider fallback={en as Record<string, string>}>{isTablet || tabletPreview ? <TabletApp /> : <Standalone />}</TranslationProvider>
  </StrictMode>,
)
