import { useEffect, useState, type ReactNode } from 'react'
import { imageIdInLine, lineKind, linkURL, noteSections, sectionCopyText, textAddresses, textLinks } from './logic/model'
import { loadSharedNote, type SharedNote } from './logic/share'

type State = { note: SharedNote; expires: Date | null } | 'loading' | 'missing' | 'failed'

/** A shared note's page (/n/<id>#<key>). With the app installed, iOS opens the link in the app instead. */
export function SharedNotePage({ id, shareKey }: { id: string; shareKey: string | null }) {
  const [state, setState] = useState<State>(shareKey ? 'loading' : 'missing')
  const load = () => {
    if (!shareKey) return
    setState('loading')
    loadSharedNote({ id, key: shareKey }).then((found) => setState(found ?? 'missing'), () => setState('failed'))
  }
  useEffect(load, [id, shareKey])
  useEffect(() => {
    const dark = matchMedia('(prefers-color-scheme: dark)')
    const apply = () => { document.documentElement.dataset.theme = dark.matches ? 'dark' : 'light' }
    apply()
    dark.addEventListener('change', apply)
    return () => dark.removeEventListener('change', apply)
  }, [])
  const title = typeof state === 'object' ? state.note.title.trim() : ''
  useEffect(() => { document.title = title || 'Shared note' }, [title])

  // The app only runs on Apple devices.
  const canHaveApp = /iPhone|iPad|Macintosh/.test(navigator.userAgent)
  return (
    <div className="shared-page">
      <header className="shared-bar">
        <span><img src="/icon.png" alt="" />Skip Alarm</span>
        {canHaveApp && shareKey && typeof state === 'object' && <a className="pill active" href={`alarmapp://shared-note/${id}#${shareKey}`}>Open in the app</a>}
      </header>
      <main className="shared-note">
        {state === 'loading' && <p className="shared-status">Loading note…</p>}
        {state === 'missing' && <p className="shared-status">This note isn’t available. Shared notes are deleted after 30 days, so it may have expired. Otherwise, check that you have the whole link.</p>}
        {state === 'failed' && <div className="shared-status"><p>The note couldn’t be opened.</p><button className="pill" onClick={load}>Try again</button></div>}
        {typeof state === 'object' && <>
          {title && <h1>{title}</h1>}
          <NoteBody note={state.note} />
          {state.expires && <p className="shared-expiry">This is a shared copy. It will be deleted on {state.expires.toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' })}.</p>}
        </>}
      </main>
    </div>
  )
}

function NoteBody({ note }: { note: SharedNote }) {
  const [copied, setCopied] = useState<number | null>(null)
  const lines = note.body.split('\n')
  const sections = noteSections(note.body)
  const line = (text: string, key: number) => {
    const image = imageIdInLine(text)
    if (image) return note.images[image] ? <img key={key} src={`data:image/jpeg;base64,${note.images[image]}`} alt="" /> : null
    const kind = lineKind(text)
    if (kind !== 'checked' && kind !== 'unchecked') return <div key={key}>{text ? withLinks(text) : '\u200b'}</div>
    return <div key={key}><span className="box">{text[0]}</span> <span className={kind === 'checked' ? 'done' : ''}>{withLinks(text.slice(2))}</span></div>
  }
  const out: ReactNode[] = []
  let at = 0, next = 0
  for (let i = 0; i < lines.length; i++) {
    const section = sections[next]
    if (section?.open[0] !== at) { out.push(line(lines[i], i)); at += lines[i].length + 1; continue }
    // A copyable section: everything up to its closing "```" line, in a box.
    const index = next++
    const first = i
    at += lines[i].length + 1
    const inside: ReactNode[] = []
    while (at !== section.close[0]) { i++; inside.push(line(lines[i], i)); at += lines[i].length + 1 }
    i++
    at += lines[i].length + 1
    out.push(
      <div key={first} className="shared-section">
        <button aria-label={copied === index ? 'Copied' : 'Copy'} onClick={() => {
          navigator.clipboard?.writeText(sectionCopyText(note.body, section)).catch(() => {})
          setCopied(index)
          setTimeout(() => setCopied((c) => (c === index ? null : c)), 1500)
        }}>{copied === index ? '✓' : '⧉'}</button>
        {inside}
      </div>,
    )
  }
  return <div className="shared-body">{out}</div>
}

/** Links as tappable words. Someone else wrote this note: only ordinary kinds of links are opened. */
function withLinks(text: string): ReactNode {
  const links = [
    ...textLinks(text).map((l) => ({ start: l.start, end: l.end, label: text.slice(l.labelStart, l.labelEnd), address: l.address })),
    ...textAddresses(text).map(([start, end]) => ({ start, end, label: text.slice(start, end), address: text.slice(start, end) })),
  ].sort((a, b) => a.start - b.start)
  const parts: ReactNode[] = []
  let at = 0
  for (const l of links) {
    const url = linkURL(l.address)
    parts.push(text.slice(at, l.start), /^(https?|mailto|tel):/i.test(url)
      ? <a key={l.start} href={url} title={l.address} target="_blank" rel="noreferrer">{l.label}</a> : l.address)
    at = l.end
  }
  parts.push(text.slice(at))
  return <>{parts}</>
}
