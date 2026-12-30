import { createRoot } from 'react-dom/client'
import { parseShareLink } from './logic/share'
import { SharedNotePage } from './SharedNotePage'
import './note.css'

const link = parseShareLink(location)
if (link) createRoot(document.getElementById('root')!).render(<SharedNotePage id={link.id} shareKey={link.key} />)
else location.replace('/')
