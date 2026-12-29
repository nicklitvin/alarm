import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { SwipeRow } from '../components/SwipeRow'
import { Alert, BottomAction, Section, TabHeader } from '../components/ui'
import { useLinkMenu } from '../components/LinkMenu'
import { linkCaret, linkEdit, linkExpanded, linkURL, linkifyAddressEndingAt, textLinks, listBackspace, noteSections, sectionSlashCommand, removeSection, sectionCaret, sectionCopyText, sectionEdit, sectionReturn, toggleSection, type NoteSection, firstLineCaret, checklistProgress, checklistReturn, lineBounds, lineKind, noteCopyText, notePreview, noteTitle, sortNotes, searchNotes, toggleItem, toggleList, autoBullet, dictationAnchor, dictationInsert, uid, imageIdInLine, insertImage, noteImageIds, trashNote, type ListStyle, type Note } from '../logic/model'
import { useWide } from '../logic/layout'
import { shareNote } from '../logic/share'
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
  // Share Link: saves an encrypted copy of the note online and copies its link.
  const [sharing, setSharing] = useState(false)
  const [shareFailed, setShareFailed] = useState(false)
  const share = async (note: Note, pictures?: Record<string, string>) => {
    setSharing(true)
    try {
      const link = shareNote(note, pictures)
      try {
        // Safari only allows copying during the click, so it's handed the link before it's ready.
        await navigator.clipboard.write([new ClipboardItem({ 'text/plain': link.then((l) => new Blob([l], { type: 'text/plain' })) })])
      } catch {
        await navigator.clipboard.writeText(await link)
      }
      setCopied(note.id)
      setTimeout(() => setCopied((c) => (c === note.id ? null : c)), 1500)
    } catch {
      setShareFailed(true)
    } finally {
      setSharing(false)
    }
  }
  return { copied, copy, sharing, share, shareFailed, dismissShareFailed: () => setShareFailed(false) }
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
      {live.length === 0 && <div className="empty-state" style={{ paddingTop: 80 }}><div className="big">🗒</div><h3>No Notes</h3></div>}
      {live.length > 0 && visible.length === 0 && <div className="empty-state" style={{ paddingTop: 60 }}>No results for “{query}”</div>}
      <BottomAction label="New Note" onClick={newNote} />
    </>
  )
  // In the Mac window: the notes on the left, the open note beside them.
  if (wide) return (
    <div className="notes-split">
      <div className="notes-col">{list}</div>
      <div className="notes-detail">
        {openNote ? <NoteEditor key={openNote.id} note={openNote} onBack={close} />
          : <div className="empty-state"><div className="big">🗒</div><h3>No Note Selected</h3>Pick a note, or make a new one.</div>}
      </div>
    </div>
  )
  return list
}

function NoteEditor({ note, onBack }: { note: Note; onBack: () => void }) {
  const besideList = useWide()
  const { data, update } = useStore()
  const { copied, copy, sharing, share, shareFailed, dismissShareFailed } = useCopy()
  const [confirm, setConfirm] = useState<'share' | 'clear' | 'delete' | null>(null)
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
  // The newest text, even before React has put it on screen (voice input can update faster).
  const latestBody = useRef(note.body)
  latestBody.current = note.body
  const setBody = (text: string, caret: number) => {
    latestBody.current = text
    pendingCaret.current = caret
    edit({ body: text })
  }
  const [listMenu, setListMenu] = useState(false)
  // Voice input (VoiceDictation in the app): the browser's speech recognition, where it has one.
  const dictation = useDictation({
    begin: () => {
      const t = body.current
      const focused = !!t && document.activeElement === t
      const a = dictationAnchor(latestBody.current, focused && t ? [t.selectionStart, t.selectionEnd] : null)
      if (a.text !== latestBody.current) setBody(a.text, a.start)
      return { start: a.start, length: 0, text: a.text }
    },
    update: (spoken, at) => {
      if (latestBody.current !== at.text) return null // changed some other way: stop
      const r = dictationInsert(spoken, at.text, at.start, at.length)
      setBody(r.text, r.start + r.length)
      return { start: r.start, length: r.length, text: r.text }
    },
  })
  const linkMenu = useLinkMenu()
  // Copyable sections: where the cursor was (to step over the hidden "```" lines), the selection
  // (a fully selected section gets an orange border), the one just copied, and a swipe in progress.
  const lastCaret = useRef<number | null>(null)
  const mouseDown = useRef(false)
  const [selection, setSelection] = useState<[number, number]>([0, 0])
  const [copiedSection, setCopiedSection] = useState<number | null>(null)
  const [swipe, setSwipe] = useState<{ index: number; dx: number } | null>(null)
  const swipeStart = useRef<{ index: number; x: number; y: number; active: boolean } | null>(null)
  const overlay = useRef<HTMLDivElement>(null)
  const sections = noteSections(note.body)
  const applySectionEdit = (r: ReturnType<typeof sectionEdit>) => {
    if (!r) return false
    const t = body.current
    if (r.kind === 'replace') setBody(r.text, r.caret)
    else if (t) { t.setSelectionRange(r.start, r.end); setSelection([r.start, r.end]) }
    return true
  }
  const keepCaretOffFences = () => {
    const t = body.current
    if (!t) return
    setSelection([t.selectionStart, t.selectionEnd])
    if (t.selectionStart === t.selectionEnd && !mouseDown.current) {
      const move = sectionCaret(t.selectionStart, lastCaret.current, t.value)
      // Links are one piece: the cursor never stops inside one.
      const link = move ? null : linkCaret(t.selectionStart, lastCaret.current, t.value)
      if (move?.needsLine) setBody(t.value + '\n', t.value.length + 1)
      else if (move) t.setSelectionRange(move.caret, move.caret)
      else if (link !== null) t.setSelectionRange(link, link)
    }
    lastCaret.current = t.selectionStart
  }
  const copySection = (s: NoteSection, index: number) => {
    navigator.clipboard?.writeText(sectionCopyText(note.body, s)).catch(() => {})
    setCopiedSection(index)
    setTimeout(() => setCopiedSection((c) => (c === index ? null : c)), 1500)
  }
  // Swiping a section left (a finger, or a mouse drag) deletes it.
  const sectionAt = (x: number, y: number) => [...(overlay.current?.querySelectorAll('.copy-section') ?? [])]
    .findIndex((el) => { const r = el.getBoundingClientRect(); return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom })
  const makeSection = () => {
    setListMenu(false)
    const t = body.current
    if (!t) return
    const focused = document.activeElement === t
    let text = t.value
    let start = t.selectionStart, end = t.selectionEnd
    if (!focused) { if (text && !text.endsWith('\n')) text += '\n'; start = end = text.length }
    const r = toggleSection(text, start, end)
    setBody(r.text, r.caret)
  }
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
        {/* Undo and Redo always there; Copy, Share Link, Cut, Clear and Delete in one menu. */}
        <div style={{ display: 'flex', gap: 8, position: 'relative' }}>
          <div className="header-pill">
            <button className="icon-btn" aria-label="Undo" title="Undo" disabled={!undoStack.current.length} onClick={() => step(undoStack, redoStack)}>↶</button>
            <button className="icon-btn" aria-label="Redo" title="Redo" disabled={!redoStack.current.length} onClick={() => step(redoStack, undoStack)}>↷</button>
          </div>
          <button className="icon-btn" aria-label={copied === note.id ? 'Copied' : 'More'} onClick={() => setMoreMenu(!moreMenu)}>{copied === note.id ? '✓' : sharing ? '…' : '⋯'}</button>
          {moreMenu && (
            <div className="list-menu more-menu" role="menu">
              <button role="menuitem" disabled={!note.title && !note.body} onClick={() => { copy(note); setMoreMenu(false) }}><span>Copy</span><span className="list-menu-icon">⧉</span></button>
              <button role="menuitem" disabled={sharing || (!note.title && !note.body)} onClick={() => { setConfirm('share'); setMoreMenu(false) }}><span>Share Link</span><span className="list-menu-icon">🔗︎</span></button>
              {/* Cut: everything below the title (Undo brings it back). */}
              <button role="menuitem" disabled={!note.body} onClick={() => { copy({ ...note, title: '' }); edit({ body: '' }); setMoreMenu(false) }}><span>Cut</span><span className="list-menu-icon">✂︎</span></button>
              <button role="menuitem" disabled={!note.body} onClick={() => { setConfirm('clear'); setMoreMenu(false) }}><span>Clear</span><span className="list-menu-icon">⌫</span></button>
              <button role="menuitem" className="red" onClick={() => { setConfirm('delete'); setMoreMenu(false) }}><span>Delete</span><span className="list-menu-icon">🗑︎</span></button>
            </div>
          )}
        </div>
      </div>
      {confirm === 'share' && <Alert title="Share This Note With a Link?" plain action="Copy Link"
        message={<>A copy of this note, pictures included, is encrypted and saved online. Anyone with the link can read it and add it to their own notes.<br /><br />Changes you make later aren't added. After 30 days the copy is deleted and the link stops working.</>}
        onCancel={() => setConfirm(null)} onConfirm={() => { void share(note, data.noteImages); setConfirm(null) }} />}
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
        <div className="note-body"
          onPointerDown={(e) => {
            const index = sectionAt(e.clientX, e.clientY)
            swipeStart.current = index >= 0 ? { index, x: e.clientX, y: e.clientY, active: false } : null
          }}
          onPointerMove={(e) => {
            const s = swipeStart.current
            if (!s) return
            const dx = e.clientX - s.x, dy = e.clientY - s.y
            if (!s.active) {
              if (Math.abs(dy) > 12) { swipeStart.current = null; return }
              if (dx > -12 || Math.abs(dx) < Math.abs(dy) * 1.5) return
              s.active = true
              e.currentTarget.setPointerCapture(e.pointerId)
            }
            window.getSelection()?.removeAllRanges()
            setSwipe({ index: s.index, dx: Math.min(0, dx) })
          }}
          onPointerUp={() => {
            const s = swipeStart.current
            swipeStart.current = null
            if (!s?.active || !swipe) { setSwipe(null); return }
            const width = overlay.current?.querySelectorAll('.copy-section')[s.index]?.getBoundingClientRect().width ?? 300
            const section = sections[s.index]
            if (section && -swipe.dx > width * 0.4) {
              const r = removeSection(note.body, section)
              pendingCaret.current = null
              edit({ body: r.text })
            }
            setSwipe(null)
          }}
          onPointerCancel={() => { swipeStart.current = null; setSwipe(null) }}>
          <div className="note-backdrop" aria-hidden>
            <NoteLines body={note.body} sections={sections} render={(line, i) => {
              const kind = lineKind(line)
              // A picture line: its text stays (invisible) so wrapping matches; a chip sits on it.
              if (imageIdInLine(line)) return <div key={i} className="img-line"><span className="img-token">{line}</span><span className="img-chip">🖼 Image</span></div>
              return <div key={i}>{kind === 'plain' || kind === 'bullet' ? (line ? withLinks(line) : '\u200b')
                : <><span className={`box ${kind}`}>{line[0]}</span> <span className={kind === 'checked' ? 'done' : ''}>{line.length > 2 ? withLinks(line.slice(2)) : '\u200b'}</span></>}</div>
            }} section={(s, index, children) => (
              <div key={`s${index}`} className="copy-track">
                {swipe?.index === index && <div className="swipe-red"><span>🗑︎</span></div>}
                <div className={`copy-section ${selection[0] === s.whole[0] && selection[1] === s.whole[1] ? 'selected' : ''}`}
                  style={swipe?.index === index ? { transform: `translateX(${swipe.dx}px)` } : undefined}>{children}</div>
              </div>
            )} />
          </div>
          {/* Above the text: just each section's copy button (everything else is see-through). */}
          <div className="note-overlay" ref={overlay}>
            <NoteLines body={note.body} sections={sections} render={(line, i) => <div key={i}>{line || '\u200b'}</div>}
              section={(s, index, children) => (
                <div key={`s${index}`} className="copy-section">
                  {children}
                  <button className="copy-btn" aria-label={copiedSection === index ? 'Copied' : 'Copy'} title="Copy"
                    style={swipe?.index === index ? { visibility: 'hidden' } : undefined}
                    onPointerDown={(e) => e.stopPropagation()} onMouseDown={(e) => e.preventDefault()}
                    onClick={() => copySection(s, index)}>{copiedSection === index ? '✓' : '⧉'}</button>
                </div>
              )} />
          </div>
          <textarea ref={body} placeholder="Start writing…" value={note.body}
            onChange={(e) => {
              // Typing "/section" makes a section.
              const slash = sectionSlashCommand(e.target.value, e.target.selectionStart)
              if (slash) setBody(slash.text, slash.caret)
              else edit({ body: e.target.value })
            }}
            onSelect={keepCaretOffFences}
            onMouseDown={() => { mouseDown.current = true }}
            onContextMenu={(e) => {
              // Make Link on selected text; Open, Copy and Remove Link on a link.
              const t = e.currentTarget
              linkMenu.open(e, t.value, t.selectionStart, t.selectionEnd, setBody)
            }}
            onCopy={(e) => {
              // Links copy as their addresses.
              const t = e.currentTarget
              const raw = t.value.slice(t.selectionStart, t.selectionEnd)
              if (!textLinks(raw).length) return
              e.preventDefault()
              e.clipboardData.setData('text/plain', linkExpanded(raw))
            }}
            onCut={(e) => {
              const t = e.currentTarget
              const start = t.selectionStart, end = t.selectionEnd
              const raw = t.value.slice(start, end)
              if (!textLinks(raw).length) return
              e.preventDefault()
              e.clipboardData.setData('text/plain', linkExpanded(raw))
              setBody(t.value.slice(0, start) + t.value.slice(end), start)
            }}
            onMouseUp={(e) => {
              mouseDown.current = false
              // Clicking the word "link" opens it.
              {
                const t = e.currentTarget
                const at = t.selectionStart
                const link = t.selectionStart === t.selectionEnd && textLinks(t.value).find((l) => at > l.labelStart && at < l.labelEnd)
                if (link) { window.open(linkURL(link.address), '_blank', 'noreferrer'); t.setSelectionRange(link.end, link.end); return }
              }
              // A click on a section's top or bottom edge (its hidden "```" lines) selects the whole section: Delete removes it.
              const t = e.currentTarget
              const at = t.selectionStart
              const s = t.selectionStart === t.selectionEnd && sections.find((x) => (at >= x.open[0] && at <= x.open[1]) || (at >= x.close[0] && at <= x.close[1]))
              if (s) { t.setSelectionRange(s.whole[0], s.whole[1]); setSelection(s.whole) } else keepCaretOffFences()
            }}
            onPaste={(e) => {
              // Pasting a picture: saved (small) and put on a line of its own.
              const file = [...e.clipboardData.items].find((item) => item.type.startsWith('image/'))?.getAsFile()
              if (!file) {
                // A pasted web address becomes a link.
                const t = e.currentTarget
                const r = linkEdit(t.value, t.selectionStart, t.selectionEnd, e.clipboardData.getData('text/plain'))
                if (r) { e.preventDefault(); setBody(r.text, r.caret) }
                return
              }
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
              const start = t.selectionStart, end = t.selectionEnd
              // Copyable sections stay whole (Backspace at the edge selects one; Delete removes it).
              if (!e.metaKey && !e.ctrlKey && !e.altKey) {
                const returned = e.key === 'Enter' && start === end ? sectionReturn(t.value, start) : null
                const r = e.key === 'Backspace' ? sectionEdit(t.value, start === end ? Math.max(0, start - 1) : start, end, '')
                  : e.key === 'Delete' ? sectionEdit(t.value, start, start === end ? Math.min(t.value.length, end + 1) : end, '')
                  : e.key === 'Enter' ? sectionEdit(t.value, start, end, '\n') ?? (returned && { kind: 'replace' as const, ...returned })
                  : e.key.length === 1 ? sectionEdit(t.value, start, end, e.key) : null
                if (r) { e.preventDefault(); applySectionEdit(r); return }
                // Links are one piece: deleting into one takes it all; typing inside one goes after it.
                const linked = e.key === 'Backspace' ? linkEdit(t.value, start === end ? Math.max(0, start - 1) : start, end, '')
                  : e.key === 'Delete' ? linkEdit(t.value, start, start === end ? Math.min(t.value.length, end + 1) : end, '')
                  : e.key.length === 1 ? linkEdit(t.value, start, end, e.key) : null
                if (linked) { e.preventDefault(); setBody(linked.text, linked.caret); return }
                // A space or Return right after a web address makes it a link.
                const typed = (e.key === ' ' || e.key === 'Enter') && start === end ? linkifyAddressEndingAt(start, t.value) : null
                if (typed) {
                  e.preventDefault()
                  const at = start + typed.growth
                  const ret = e.key === 'Enter' ? checklistReturn(typed.text, at) : null
                  if (ret) setBody(ret.text, ret.caret)
                  else setBody(typed.text.slice(0, at) + (e.key === 'Enter' ? '\n' : ' ') + typed.text.slice(at), at + 1)
                  return
                }
                // Backspace on a checkbox, bullet or number removes it whole.
                const list = e.key === 'Backspace' ? listBackspace(t.value, start === end ? start - 1 : start, end) : null
                if (list) { e.preventDefault(); setBody(list.text, list.caret); return }
              }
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
      {linkMenu.element}
      {shareFailed && (
        <div className="alert-backdrop" onClick={dismissShareFailed}>
          <div className="alert" role="alertdialog" aria-label="Couldn't Share This Note" onClick={(e) => e.stopPropagation()}>
            <div className="alert-text"><b>Couldn't Share This Note</b><span>Check your internet connection and try again.</span></div>
            <div className="alert-buttons"><button onClick={dismissShareFailed}>OK</button></div>
          </div>
        </div>
      )}
      {dictation.problem && (
        <div className="alert-backdrop" onClick={() => dictation.setProblem(null)}>
          <div className="alert" role="alertdialog" aria-label="Voice Input Isn't Available" onClick={(e) => e.stopPropagation()}>
            <div className="alert-text"><b>Voice Input Isn't Available</b><span>{dictation.problem}</span></div>
            <div className="alert-buttons"><button onClick={() => dictation.setProblem(null)}>OK</button></div>
          </div>
        </div>
      )}
      {/* The microphone (voice input), and while writing one list button (numbered, bulleted or checklist) and a checkmark that finishes. */}
      <div className="float-check-wrap">
        <button className={'float-mic' + (dictation.listening ? ' listening' : '')}
          aria-label={dictation.listening ? 'Stop Voice Input' : 'Voice Input'}
          onMouseDown={(e) => e.preventDefault()} onClick={dictation.toggle}>{dictation.listening ? '■' : '🎙'}</button>
        {typing && <div className="list-menu-anchor">
          {listMenu && (
            <div className="list-menu" role="menu">
              {([['numbers', 'Numbered List', '1.'], ['bullets', 'Bulleted List', '•'], ['checklist', 'Checklist', '◯']] as const).map(([style, label, icon]) => (
                <button key={style} role="menuitem" onMouseDown={(e) => e.preventDefault()} onClick={() => makeList(style)}>
                  <span>{label}</span><span className="list-menu-icon">{icon}</span>
                </button>
              ))}
              {/* A gray box with a copy button (or type /section); inside one, it takes the box away. */}
              <button role="menuitem" className="menu-divider-above" onMouseDown={(e) => e.preventDefault()} onClick={makeSection}>
                <span>Section</span><span className="list-menu-icon">⧉</span>
              </button>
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

/** A note's lines, with each copyable section's lines (its "```" lines included) grouped in a box. */
function NoteLines({ body, sections, render, section }: {
  body: string
  sections: NoteSection[]
  render: (line: string, index: number) => React.ReactNode
  section: (s: NoteSection, index: number, children: React.ReactNode) => React.ReactNode
}) {
  const lines = body.split('\n')
  // Line index of each section's first and last line.
  const starts = new Map<number, [number, number]>()
  let pos = 0, si = 0
  const lineAt = new Map<number, number>()
  lines.forEach((l, i) => { lineAt.set(pos, i); pos += l.length + 1 })
  sections.forEach((s) => { starts.set(lineAt.get(s.open[0])!, [lineAt.get(s.close[0])!, si++]) })
  const out: React.ReactNode[] = []
  for (let i = 0; i < lines.length; i++) {
    const group = starts.get(i)
    if (!group) { out.push(render(lines[i], i)); continue }
    const [last, index] = group
    out.push(section(sections[index], index, lines.slice(i, last + 1).map((l, k) => render(l, i + k))))
    i = last
  }
  return <>{out}</>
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

/** A line for the note's backdrop: each link's "link" in blue, the rest of it dimmed (the textarea
 * on top has the same text, so it can't be hidden here as it is in the app). */
function withLinks(line: string): React.ReactNode {
  const links = textLinks(line)
  if (!links.length) return line
  const parts: React.ReactNode[] = []
  let at = 0
  links.forEach((l, i) => {
    parts.push(line.slice(at, l.start))
    parts.push(<span key={`a${i}`} className="link-rest">[</span>)
    parts.push(<span key={`b${i}`} className="text-link">{line.slice(l.labelStart, l.labelEnd)}</span>)
    parts.push(<span key={`c${i}`} className="link-rest">{line.slice(l.labelEnd, l.end)}</span>)
    at = l.end
  })
  parts.push(line.slice(at))
  return parts
}

type DictationSpot = { start: number; length: number; text: string }
type SpeechResultList = ArrayLike<ArrayLike<{ transcript: string }>>
type Recognition = {
  continuous: boolean; interimResults: boolean; lang: string
  onresult: ((e: { results: SpeechResultList }) => void) | null
  onend: (() => void) | null; onerror: ((e: { error: string }) => void) | null
  start: () => void; stop: () => void
}

/** Listens until stopped, reporting everything said so far (each update replaces the last). */
function useDictation({ begin, update }: { begin: () => DictationSpot; update: (spoken: string, at: DictationSpot) => DictationSpot | null }) {
  const [listening, setListening] = useState(false)
  const [problem, setProblem] = useState<string | null>(null)
  const rec = useRef<Recognition | null>(null)
  const spot = useRef<DictationSpot | null>(null)
  const handlers = useRef({ begin, update })
  handlers.current = { begin, update }
  useEffect(() => () => rec.current?.stop(), [])
  const stop = () => { const r = rec.current; rec.current = null; spot.current = null; setListening(false); r?.stop() }
  const toggle = () => {
    if (rec.current) { stop(); return }
    const w = window as unknown as { SpeechRecognition?: new () => Recognition; webkitSpeechRecognition?: new () => Recognition }
    const Ctor = w.SpeechRecognition ?? w.webkitSpeechRecognition
    if (!Ctor) { setProblem('This browser has no speech recognition. The app uses the iPhone’s own.'); return }
    const r = new Ctor()
    r.continuous = true
    r.interimResults = true
    r.lang = navigator.language || 'en-US'
    spot.current = handlers.current.begin()
    r.onresult = (e) => {
      if (!spot.current) return
      const spoken = Array.from(e.results).map((res) => res[0]?.transcript ?? '').join('')
      const next = handlers.current.update(spoken, spot.current)
      if (next) spot.current = next
      else stop()
    }
    r.onerror = (e) => {
      if (e.error === 'not-allowed' || e.error === 'service-not-allowed') setProblem('Allow the microphone for this page to type notes by voice.')
      stop()
    }
    r.onend = () => { if (rec.current === r) stop() }
    rec.current = r
    r.start()
    setListening(true)
  }
  return { listening, toggle, problem, setProblem }
}
