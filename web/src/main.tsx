import { createRoot } from 'react-dom/client'
import App from './App'
import { parseShareLink } from './logic/share'
import { StoreProvider } from './logic/store'
import { SharedNotePage } from './SharedNotePage'
import './styles.css'

// A shared note's link shows just that note; everything else is the UI preview.
const shared = parseShareLink(location)

createRoot(document.getElementById('root')!).render(
  shared ? <SharedNotePage id={shared.id} shareKey={shared.key} /> : (
    <StoreProvider>
      <App />
    </StoreProvider>
  ),
)
