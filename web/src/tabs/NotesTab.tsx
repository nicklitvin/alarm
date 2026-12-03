import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { SwipeRow } from '../components/SwipeRow'
import { Alert, BottomAction, Section, TabHeader } from '../components/ui'
import { firstLineCaret, checklistProgress, checklistReturn, lineBounds, lineKind, noteCopyText, notePreview, noteTitle, sortNotes, searchNotes, toggleItem, toggleList, autoBullet, uid, imageIdInLine, insertImage, noteImageIds, trashNote, type ListStyle, type Note } from '../logic/model'
import { useWide } from '../logic/layout'
import { useStore } from '../logic/store'

const progressLabel = (n: Note) => {
  const p = checklistProgress(n.body)
  return p ? <span style={{ color: p.done === p.total ? 'var(--orange)' : undefined }}> · ☑ {p.done}/{p.total}</span> : null
}

const ago = (ms: number, now: number) => {
  const m = Math.round((now - ms) / 60000)
  if (m < 1) return 'now'
  if (m < 60) return `${m} min ago`
  const h = Math.round(m / 60)
  if (h < 24) return `${h} hr ago`
  const d = Math.round(h / 24)
  return d === 1 ? 'yesterday' : `${d} days ago`
}

function useCopy() {
  const [copied, setCopied] = useState<string | null>(null)
  const copy = (note: Note) => {
    navigator.clipboard?.writeText(noteCopyText(note)).catch(() => {})
    setCopied(note.id)
    setTimeout(() => setCopied((c) => (c === note.id ? null : c)), 1500)
  }
  return { copied, copy }
}

export function NotesTab() {
  const { data, update, now, pending, clearPending } = useStore()
  const [openID, setOpenID] = useState<string | null>(null)
  const [query, setQuery] = useState('')
  const wide = useWide()
  const sort = data.settings.notesSort

  useEffect(() => {
    if (pending?.tab !== 'notes' || !pending.id) return
    if (data.notes.some((n) => n.id === pending.id)) setOpenID(pending.id)
    clearPending()
  }, [pending, data.notes, clearPending])

  const setNotes = (change: (notes: Note[]) => Note[]) => update((d) => ({ ...d, notes: change(d.notes) }))
  const q = query.trim().toLowerCase()
  // Deleted notes wait in Recently Deleted for 30 days.
  const live = data.notes.filter((n) => !n.deletedAt)
  // Searching: matching notes with the text around the match (small typos count when nothing matches exactly).
  const results = q ? searchNotes(sortNotes(live, sort), query) : null
  const visible = results ? results.map((r) => r.note) : sortNotes(live, sort)
  const hits = new Map(results?.map((r) => [r.note.id, r.hit]) ?? [])

  const openNote = openID ? data.notes.find((n) => n.id === openID) : undefined
  // Leaving a note you didn't write anything in throws it away.
  const close = () => {
    if (openNote && !openNote.title.trim() && !openNote.body.trim()) setNotes((ns) => ns.filter((n) => n.id !== openNote.id))
    setOpenID(null)
  }
  const select = (id: string) => {
    if (openNote && openNote.id !== id && !openNote.title.trim() && !openNote.body.trim()) setNotes((ns) => ns.filter((n) => n.id !== openNote.id))
    setOpenID(id)
  }

  if (openNote && !wide) return <NoteEditor note={openNote} onBack={close} />

  const newNote = () => {
    const top = Math.min(0, ...data.notes.map((n) => n.sortIndex)) - 1
    const note: Note = { id: uid(), title: '', body: '', createdAt: Date.now(), updatedAt: Date.now(), isPinned: false, sortIndex: top }
    setNotes((ns) => [...ns, note])
    select(note.id)
  }

  const info = (n: Note) => {
    const hit = hits.get(n.id)
    return (
      <div className="grow">
        <div className="ellipsis" style={{ fontWeight: 600 }}>{highlighted(noteTitle(n), n.title.trim() ? hit?.titleHighlight : undefined)}</div>
        <div className="sub ellipsis">{ago(n.updatedAt, now)}{progressLabel(n)} {hit
          ? <span style={{ color: 'var(--secondary)' }}>{highlighted(hit.snippet, hit.highlight)}</span>
          : <span style={{ color: 'var(--tertiary)' }}>{notePreview(n)}</span>}</div>
      </div>
    )
  }

  // Swipe left to delete, right to pin.
  const row = (n: Note) => (
    <SwipeRow key={n.id} dataId={n.id} onClick={() => select(n.id)} className={wide && n.id === openID ? 'selected' : ''}
      leading={{ label: n.isPinned ? 'Unpin' : 'Pin', color: 'var(--orange)', onAction: () => setNotes((ns) => ns.map((x) => (x.id === n.id ? { ...x, isPinned: !x.isPinned } : x))) }}
      trailing={{ label: 'Delete', color: 'var(--red)', onAction: () => setNotes((ns) => trashNote(ns, n.id)) }}>
      {info(n)}
    </SwipeRow>
  )

  const pinned = visible.filter((n) => n.isPinned)
  const others = visible.filter((n) => !n.isPinned)
  const list = (
    <>
      <TabHeader title="Notes" tab="notes" detail={live.length ? `${live.length} note${live.length === 1 ? '' : 's'}` : null} />
      <div style={{ padding: '0 20px 10px', position: 'sticky', top: 52, zIndex: 19, background: 'var(--bg-grouped)' }}>
        <div className="field"><span className="muted">⌕</span><input placeholder="Search Notes" value={query} onChange={(e) => setQuery(e.target.value)} /></div>
      </div>
      {pinned.length > 0 && <Section header="Pinned">{pinned.map(row)}</Section>}
      {others.length > 0 && <Section header={pinned.length ? 'Notes' : undefined}>{others.map(row)}</Section>}
      {live.length === 0 && <div className="talk-empty" style={{ paddingTop: 80 }}><div className="big">🗒</div><h3>No Notes</h3></div>}
      {live.length > 0 && visible.length === 0 && <div className="talk-empty" style={{ paddingTop: 60 }}>No results for “{query}”</div>}
      <BottomAction label="New Note" onClick={newNote} />
    </>
  )
  // In the Mac window: the notes on the left, the open note beside them.
  if (wide) return (
    <div className="notes-split">
      <div className="notes-col">{list}</div>
      <div className="notes-detail">
        {openNote ? <NoteEditor key={openNote.id} note={openNote} onBack={close} />
          : <div className="talk-empty"><div className="big">🗒</div><h3>No Note Selected</h3>Pick a note, or make a new one.</div>}
      </div>
    </div>
  )
  return list
}

function NoteEditor({ note, onBack }: { note: Note; onBack: () => void }) {
  const besideList = useWide()
  const { data, update } = useStore()
  const { copied, copy } = useCopy()
  const [confirm, setConfirm] = useState<'clear' | 'delete' | null>(null)
  const [typing, setTyping] = useState(false)
  const body = useRef<HTMLTextAreaElement>(null)

  // The text area grows with its text, so the page scrolls along as you type (instead of the text
  // scrolling inside a small box), and the caret is kept in view.
  useEffect(() => {
    const t = body.current
    if (!t) return
    t.style.height = 'auto'
    t.style.height = `${t.scrollHeight}px`
    if (document.activeElement === t) {
      const scroller = t.closest('.app-body')
      const caretBottom = t.getBoundingClientRect().bottom
      const visibleBottom = (scroller?.getBoundingClientRect().bottom ?? window.innerHeight) - 120
      if (scroller && caretBottom > visibleBottom && t.selectionEnd === t.value.length) scroller.scrollTop += caretBottom - visibleBottom
    }
  }, [note.body])

  // Undo and Redo (NoteHistory in the app): a snapshot before each change, typing grouped by pauses.
  type Snapshot = { title: string; body: string }
  const undoStack = useRef<Snapshot[]>([])
  const redoStack = useRef<Snapshot[]>([])
  const lastChange = useRef(0)
  const [, rerender] = useState(0)
  const apply = (changes: Partial<Note>) =>
    update((d) => ({ ...d, notes: d.notes.map((n) => (n.id === note.id ? { ...n, ...changes, updatedAt: Date.now() } : n)) }))
  const edit = (changes: Partial<Note>) => {
    const now = Date.now()
    if (!undoStack.current.length || now - lastChange.current > 1000) undoStack.current.push({ title: note.title, body: note.body })
    lastChange.current = now
    redoStack.current = []
    apply(changes)
    rerender((x) => x + 1)
  }
  const step = (from: React.MutableRefObject<Snapshot[]>, to: React.MutableRefObject<Snapshot[]>) => {
    const state = from.current.pop()
    if (!state) return
    to.current.push({ title: note.title, body: note.body })
    lastChange.current = 0
    apply(state)
    rerender((x) => x + 1)
  }
  const [moreMenu, setMoreMenu] = useState(false)
  // The cursor position to restore once React has put the new text in the textarea.
  const pendingCaret = useRef<number | null>(null)
  useLayoutEffect(() => {
    const t = body.current
    if (t && pendingCaret.current !== null) { t.focus(); t.setSelectionRange(pendingCaret.current, pendingCaret.current); pendingCaret.current = null }
  }, [note.body])
  const setBody = (text: string, caret: number) => {
    pendingCaret.current = caret
    edit({ body: text })
  }
  const [listMenu, setListMenu] = useState(false)
  const makeList = (style: ListStyle) => {
    setListMenu(false)
    const t = body.current
    if (!t) return
    const focused = document.activeElement === t
    let text = t.value
    let start = t.selectionStart, end = t.selectionEnd
    if (!focused) { if (text && !text.endsWith('\n')) text += '\n'; start = end = text.length }
    const r = toggleList(style, text, start, end)
    setBody(r.text, r.caret)
  }
  return (
    <>
      <div className="header plain" style={{ background: 'var(--bg)', justifyContent: 'space-between' }}>
        {/* Beside the list (Mac window) there's nothing to go back to. */}
        {besideList ? <span /> : <button className="text-btn" style={{ fontSize: 17 }} onClick={onBack}>‹ Notes</button>}
        {/* Undo and Redo always there; Copy All, Clear and Delete in one menu. */}
        <div style={{ display: 'flex', gap: 8, position: 'relative' }}>
          <div className="header-pill">
            <button className="icon-btn" aria-label="Undo" title="Undo" disabled={!undoStack.current.length} onClick={() => step(undoStack, redoStack)}>↶</button>
            <button className="icon-btn" aria-label="Redo" title="Redo" disabled={!redoStack.current.length} onClick={() => step(redoStack, undoStack)}>↷</button>
          </div>
          <button className="icon-btn" aria-label={copied === note.id ? 'Copied' : 'More'} onClick={() => setMoreMenu(!moreMenu)}>{copied === note.id ? '✓' : '⋯'}</button>
          {moreMenu && (
            <div className="list-menu more-menu" role="menu">
              <button role="menuitem" disabled={!note.title && !note.body} onClick={() => { copy(note); setMoreMenu(false) }}><span>Copy All</span><span className="list-menu-icon">⧉</span></button>
              <button role="menuitem" disabled={!note.body} onClick={() => { setConfirm('clear'); setMoreMenu(false) }}><span>Clear</span><span className="list-menu-icon">⌫</span></button>
              <button role="menuitem" className="red" onClick={() => { setConfirm('delete'); setMoreMenu(false) }}><span>Delete</span><span className="list-menu-icon">🗑︎</span></button>
            </div>
          )}
        </div>
      </div>
      {confirm === 'clear' && <Alert title="Clear this note?" message="Everything you wrote is removed. The title stays. Undo brings it back." action="Clear"
        onCancel={() => setConfirm(null)} onConfirm={() => { edit({ body: '' }); setConfirm(null) }} />}
      {confirm === 'delete' && <Alert title="Delete this note?" message="It stays in Recently Deleted (Notes settings) for 30 days." action="Delete"
        onCancel={() => setConfirm(null)} onConfirm={() => { update((d) => ({ ...d, notes: trashNote(d.notes, note.id) })); onBack() }} />}
      {/* Tapping the empty space below the text keeps writing at the end. */}
      <div className="note-editor" style={{ background: 'var(--bg)', minHeight: '100%' }}
        onFocus={() => setTyping(true)} onBlur={() => setTyping(false)}
        onClick={(e) => { if (e.target === e.currentTarget) { const t = body.current; t?.focus(); t?.setSelectionRange(t.value.length, t.value.length) } }}>
        <input autoFocus={!note.title && !note.body} placeholder="Title" value={note.title} onChange={(e) => edit({ title: e.target.value })}
          onKeyDown={(e) => {
            // Return in the title goes to the start of the note's first line.
            if (e.key !== 'Enter') return
            e.preventDefault()
            const t = body.current
            if (!t) return
            const caret = firstLineCaret(t.value)
            t.focus(); t.setSelectionRange(caret, caret)
          }} />
        {/* Checklist boxes and strikethrough are drawn by a copy of the text behind the (transparent) textarea. */}
        <div className="note-body">
          <div className="note-backdrop" aria-hidden>
            {note.body.split('\n').map((line, i) => {
              const kind = lineKind(line)
              // A picture line: its text stays (invisible) so wrapping matches; a chip sits on it.
              if (imageIdInLine(line)) return <div key={i} className="img-line"><span className="img-token">{line}</span><span className="img-chip">🖼 Image</span></div>
              return <div key={i}>{kind === 'plain' || kind === 'bullet' ? (line || '\u200b')
                : <><span className={`box ${kind}`}>{line[0]}</span> <span className={kind === 'checked' ? 'done' : ''}>{line.slice(2) || '\u200b'}</span></>}</div>
            })}
          </div>
          <textarea ref={body} placeholder="Start writing…" value={note.body} onChange={(e) => edit({ body: e.target.value })}
            onPaste={(e) => {
              // Pasting a picture: saved (small) and put on a line of its own.
              const file = [...e.clipboardData.items].find((item) => item.type.startsWith('image/'))?.getAsFile()
              if (!file) return
              e.preventDefault()
              const t = e.currentTarget
              const at = t.selectionStart, end = t.selectionEnd
              shrinkImage(file).then((url) => {
                const id = uid()
                const r = insertImage(t.value.slice(0, at) + t.value.slice(end), id, at)
                update((d) => ({ ...d, noteImages: { ...(d.noteImages ?? {}), [id]: url } }))
                setBody(r.text, r.caret)
              })
            }}
            onKeyDown={(e) => {
              const t = e.currentTarget
              if (t.selectionStart !== t.selectionEnd) return
              const r = e.key === 'Enter' ? checklistReturn(t.value, t.selectionStart) : e.key === ' ' ? autoBullet(t.value, t.selectionStart) : null
              if (!r) return
              e.preventDefault()
              setBody(r.text, r.caret)
            }}
            onClick={(e) => {
              // A click on a box (the first character of an item) checks it off.
              const t = e.currentTarget
              const at = t.selectionStart
              const [s] = lineBounds(t.value, at)
              if (t.selectionStart !== t.selectionEnd || at - s > 1) return
              const toggled = toggleItem(t.value, s)
              if (toggled !== null) setBody(toggled, s + 2)
            }} />
        </div>
        {/* The pictures themselves (the app shows them inline, on their lines). */}
        {noteImageIds(note.body).length > 0 && (
          <div className="note-pictures">
            {noteImageIds(note.body).map((id) => data.noteImages?.[id] && <img key={id} src={data.noteImages[id]} alt="" />)}
          </div>
        )}
      </div>
      {/* While writing: one list button (numbered, bulleted or checklist) and a checkmark that finishes. Just opening a note shows neither. */}
      <div className="float-check-wrap">
        {typing && <div className="list-menu-anchor">
          {listMenu && (
            <div className="list-menu" role="menu">
              {([['numbers', 'Numbered List', '1.'], ['bullets', 'Bulleted List', '•'], ['checklist', 'Checklist', '◯']] as const).map(([style, label, icon]) => (
                <button key={style} role="menuitem" onMouseDown={(e) => e.preventDefault()} onClick={() => makeList(style)}>
                  <span>{label}</span><span className="list-menu-icon">{icon}</span>
                </button>
              ))}
            </div>
          )}
          <button className="float-list" aria-label="Lists" aria-expanded={listMenu} onMouseDown={(e) => e.preventDefault()} onClick={() => setListMenu(!listMenu)}>•≡</button>
        </div>}
        {typing && <button className="float-check" aria-label="Done" onMouseDown={(e) => e.preventDefault()}
          onClick={() => (document.activeElement as HTMLElement | null)?.blur()}>✓</button>}
      </div>
    </>
  )
}

/** A pasted picture as a small JPEG data URL (at most 900 px), so it fits in the preview's storage. */
function shrinkImage(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.onload = () => {
      const scale = Math.min(1, 900 / Math.max(img.width, img.height))
      const canvas = document.createElement('canvas')
      canvas.width = Math.round(img.width * scale)
      canvas.height = Math.round(img.height * scale)
      canvas.getContext('2d')?.drawImage(img, 0, 0, canvas.width, canvas.height)
      URL.revokeObjectURL(img.src)
      resolve(canvas.toDataURL('image/jpeg', 0.8))
    }
    img.onerror = reject
    img.src = URL.createObjectURL(file)
  })
}

/** `text` with the search match in bold orange. */
function highlighted(text: string, range?: [number, number]) {
  if (!range) return text
  const [at, len] = range
  return <>{text.slice(0, at)}<b className="search-match">{text.slice(at, at + len)}</b>{text.slice(at + len)}</>
}
