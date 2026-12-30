// Reading a note's text: pictures, checklists, copyable sections and links (mirrors the app's Swift code).

const IMAGE_LINE = /^\[image:([A-Za-z0-9-]+)\]$/

export const imageIdInLine = (line: string) => line.match(IMAGE_LINE)?.[1] ?? null

const readableNote = (body: string) => {
  const lines = body.split('\n')
  const fences = fenceLineIndices(lines)
  return lines.flatMap((l, i) => (fences.has(i) ? [] : [imageIdInLine(l) ? '[Image]' : l])).join('\n')
}

const FENCE = '```'

type NoteSection = { open: [number, number]; close: [number, number]; content: [number, number]; whole: [number, number] }

const isFence = (line: string) => line.trim() === FENCE

export function noteSections(text: string): NoteSection[] {
  if (!text.includes(FENCE)) return []
  const out: NoteSection[] = []
  let open: [number, number] | null = null
  let pos = 0
  for (const line of text.split('\n')) {
    const r: [number, number] = [pos, pos + line.length]
    if (isFence(line)) {
      if (open) {
        const cs = open[1] + 1
        const start = Math.min(cs, r[0])
        out.push({ open, close: r, content: [start, start + Math.max(0, r[0] - 1 - cs)], whole: [open[0], r[1]] })
        open = null
      } else open = r
    }
    pos += line.length + 1
  }
  return out
}

function fenceLineIndices(lines: string[]): Set<number> {
  const out = new Set<number>()
  let open: number | null = null
  lines.forEach((line, i) => {
    if (!isFence(line)) return
    if (open === null) { open = i; return }
    out.add(open); out.add(i); open = null
  })
  return out
}

export const sectionCopyText = (text: string, s: NoteSection) => linkExpanded(readableNote(text.slice(s.content[0], s.content[1])))

const UNCHECKED = '☐ '

const CHECKED = '☑ '

const BULLET = '• '

type LineKind = 'plain' | 'unchecked' | 'checked' | 'bullet' | 'numbered'

const NUMBER = /^(\d{1,3})\. /

export const lineKind = (line: string): LineKind =>
  line.startsWith(UNCHECKED) ? 'unchecked' : line.startsWith(CHECKED) ? 'checked' : line.startsWith(BULLET) ? 'bullet'
    : NUMBER.test(line) ? 'numbered' : 'plain'

const LINK_LABEL = 'link'

const LINK_OPEN = `[${LINK_LABEL}](`

interface TextLink { start: number; end: number; labelStart: number; labelEnd: number; address: string }

export function textLinks(text: string): TextLink[] {
  const out: TextLink[] = []
  let from = 0
  while (from < text.length) {
    const found = text.indexOf(LINK_OPEN, from)
    if (found < 0) break
    let i = found + LINK_OPEN.length, depth = 0, end = -1
    for (; i < text.length; i++) {
      const c = text[i]
      if (c === ' ' || c === '\n' || c === '\t') break
      if (c === '(') depth++
      if (c === ')') { if (depth === 0) { end = i; break } depth-- }
    }
    if (end > found + LINK_OPEN.length) {
      out.push({ start: found, end: end + 1, labelStart: found + 1, labelEnd: found + 1 + LINK_LABEL.length, address: text.slice(found + LINK_OPEN.length, end) })
      from = end + 1
    } else from = found + LINK_OPEN.length
  }
  return out
}

const rewriteLinks = (text: string, f: (l: TextLink) => string) => {
  let out = '', at = 0
  for (const l of textLinks(text)) { out += text.slice(at, l.start) + f(l); at = l.end }
  return out + text.slice(at)
}

const linkExpanded = (text: string) => rewriteLinks(text, (l) => l.address)

export function linkURL(address: string): string {
  const a = address.trim()
  if (/^[a-z][a-z0-9+.-]*:(?!\d)/i.test(a)) return a
  if (a.includes('@') && !a.includes('/')) return 'mailto:' + a
  return 'https://' + a
}

const TLDS = 'com|org|net|io|dev|app|co|edu|gov|me|ai|ly|gg|tv|uk|ca|de|fr|ru|us|info|xyz|so|to|fm|it|nl|es|jp|au|in|be|ch|se|pl|br|link|page|site|blog|news|shop'

const ADDRESS = new RegExp(`(?<![\\w@.\\-/])(?:(?:https?://|www\\.)[^\\s<>\\[\\]"'\`]+|[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\\.(?:${TLDS})(?![\\w\\-@])(?:[/?#:][^\\s<>\\[\\]"'\`]*)?)`, 'gi')

export function textAddresses(text: string): [number, number][] {
  const existing = textLinks(text)
  const out: [number, number][] = []
  for (const m of text.matchAll(ADDRESS)) {
    const start = m.index ?? 0
    let end = start + m[0].length
    while (end > start) {
      const sub = text.slice(start, end), last = sub[sub.length - 1]
      const unbalanced = last === ')' && (sub.match(/\(/g)?.length ?? 0) < (sub.match(/\)/g)?.length ?? 0)
      if (!'.,;:!?'.includes(last) && !unbalanced) break
      end--
    }
    const sub = text.slice(start, end).toLowerCase()
    if (end - start <= 3 || sub.endsWith('://') || sub === 'www.') continue
    if (existing.some((l) => l.start < end && start < l.end)) continue
    out.push([start, end])
  }
  return out
}
