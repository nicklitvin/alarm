import { useEffect, useState, type ReactNode } from 'react'
import { LINK_LABEL, linkAt, linkURL, makeLink, removeLink, textLinks } from '../logic/model'

/** Text with each "[link](…)" shown as a blue "link" that opens its address (LinkEditing.style). */
export function LinkedText({ text }: { text: string }) {
  const links = textLinks(text)
  if (!links.length) return <>{text}</>
  const parts: ReactNode[] = []
  let at = 0
  links.forEach((l, i) => {
    parts.push(text.slice(at, l.start))
    parts.push(<a key={i} className="text-link" href={linkURL(l.address)} target="_blank" rel="noreferrer" title={l.address}
      onClick={(e) => e.stopPropagation()} onPointerDown={(e) => e.stopPropagation()}>{LINK_LABEL}</a>)
    at = l.end
  })
  parts.push(text.slice(at))
  return <>{parts}</>
}

type Apply = (text: string, caret: number) => void
interface MenuState { x: number; y: number; items: { label: string; icon: string; run: () => void }[] }

/**
 * The edit menu's link items (LinkEditing.menuItems): Open, Copy and Remove Link on a link; Make
 * Link on other selected text. Right-click (or long-press) a selection to see it.
 */
export function useLinkMenu() {
  const [menu, setMenu] = useState<MenuState | null>(null)
  useEffect(() => {
    if (!menu) return
    const close = () => setMenu(null)
    window.addEventListener('pointerdown', close)
    return () => window.removeEventListener('pointerdown', close)
  }, [menu])

  /** Call from onContextMenu; returns false (and shows nothing) when there's nothing to offer. */
  const open = (e: React.MouseEvent, text: string, start: number, end: number, apply: Apply) => {
    const link = linkAt(text, start, end)
    const made = link ? null : makeLink(text, start, end)
    if (!link && !made) return false
    e.preventDefault()
    const items = link
      ? [
          { label: 'Open Link', icon: '🧭', run: () => window.open(linkURL(link.address), '_blank', 'noreferrer') },
          { label: 'Copy Link', icon: '⧉', run: () => { navigator.clipboard?.writeText(link.address).catch(() => {}) } },
          { label: 'Remove Link', icon: '⊖', run: () => { const r = removeLink(link, text); apply(r.text, r.caret) } },
        ]
      : [{ label: 'Make Link', icon: '🔗', run: () => apply(made!.text, made!.caret) }]
    setMenu({ x: e.clientX, y: e.clientY, items })
    return true
  }

  const element = menu && (
    <div className="list-menu link-menu" role="menu" style={{ position: 'fixed', left: menu.x, top: menu.y }}
      onPointerDown={(e) => e.stopPropagation()}>
      {menu.items.map((item) => (
        <button key={item.label} role="menuitem" onMouseDown={(e) => e.preventDefault()} onClick={() => { item.run(); setMenu(null) }}>
          <span>{item.label}</span><span className="list-menu-icon">{item.icon}</span>
        </button>
      ))}
    </div>
  )
  return { open, element }
}
