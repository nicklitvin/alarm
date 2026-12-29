// Sharing a note as a link (mirrors App/Notes/NoteShare.swift and NoteSharing.swift). The note and
// its pictures are encrypted here (AES-GCM: 12-byte nonce, text, 16-byte tag) and saved by
// api/notes.ts; the key is only in the link: https://…/n/<id>#<key>.
import { imageIdInLine, imageToken, noteImageIds, type Note } from './model'

export interface SharedNote {
  version: 1
  title: string
  body: string
  /** JPEGs as base64, by the ID on their "[image:<id>]" line. */
  images: Record<string, string>
}
export interface ShareLink { id: string; key: string }

const toHex = (bytes: Uint8Array) => Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
const fromHex = (hex: string) => Uint8Array.from(hex.match(/../g) ?? [], (h) => parseInt(h, 16))

/** The shared note a page address points at; the key is null if the link was cut short. */
export function parseShareLink(url: URL | Location): { id: string; key: string | null } | null {
  const id = url.pathname.match(/^\/n\/([^/]*)\/?$/)?.[1]
  if (id === undefined) return null
  const key = url.hash.slice(1).toLowerCase()
  return { id: id.toLowerCase(), key: /^[0-9a-f]{32}$/.test(key) ? key : null }
}

const importKey = (key: Uint8Array<ArrayBuffer>, use: KeyUsage) => crypto.subtle.importKey('raw', key, 'AES-GCM', false, [use])

export async function encryptNote(note: SharedNote): Promise<{ data: Uint8Array<ArrayBuffer>; key: string }> {
  const key = crypto.getRandomValues(new Uint8Array(16)), iv = crypto.getRandomValues(new Uint8Array(12))
  const sealed = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await importKey(key, 'encrypt'), new TextEncoder().encode(JSON.stringify(note)))
  const data = new Uint8Array(12 + sealed.byteLength)
  data.set(iv)
  data.set(new Uint8Array(sealed), 12)
  return { data, key: toHex(key) }
}

export async function decryptNote(data: ArrayBuffer, key: string): Promise<SharedNote> {
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: data.slice(0, 12) }, await importKey(fromHex(key), 'decrypt'), data.slice(12))
  return JSON.parse(new TextDecoder().decode(plain)) as SharedNote
}

/** Saves an encrypted copy of the note, and returns its link. */
export async function shareNote(note: Note, pictures: Record<string, string> = {}): Promise<string> {
  // The app's picture IDs are UUIDs; the preview's own are shorter.
  const ids = new Map(noteImageIds(note.body).filter((id) => pictures[id]).map((id) => [id, crypto.randomUUID().toUpperCase()]))
  const body = note.body.split('\n').flatMap((line) => {
    const id = imageIdInLine(line)
    if (!id) return [line]
    const shared = ids.get(id)
    return shared ? [imageToken(shared)] : []
  }).join('\n')
  const images = Object.fromEntries([...ids].map(([id, shared]) => [shared, pictures[id].slice(pictures[id].indexOf(',') + 1)]))
  const { data, key } = await encryptNote({ version: 1, title: note.title, body, images })
  const response = await fetch('/api/notes', { method: 'POST', headers: { 'content-type': 'application/octet-stream' }, body: data })
  if (!response.ok) throw new Error(`sharing failed: ${response.status}`)
  const { id } = (await response.json()) as { id: string }
  return `${location.origin}/n/${id}#${key}`
}

/** The shared note and when its copy is deleted, or null if there's no such note (any more). */
export async function loadSharedNote({ id, key }: ShareLink): Promise<{ note: SharedNote; expires: Date | null } | null> {
  const response = await fetch(`/api/notes?id=${encodeURIComponent(id)}`)
  if (response.status === 404) return null
  if (!response.ok) throw new Error(`loading failed: ${response.status}`)
  const expires = response.headers.get('x-note-expires')
  return { note: await decryptNote(await response.arrayBuffer(), key), expires: expires ? new Date(expires) : null }
}
