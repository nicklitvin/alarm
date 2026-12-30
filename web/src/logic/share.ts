// Opening a note shared as a link (App/Notes/NoteShare.swift and NoteSharing.swift make them). The app
// encrypts the note and its pictures (AES-GCM: 12-byte nonce, text, 16-byte tag) and api/notes.ts saves
// it; the key is only in the link: https://…/n/<id>#<key>.

export interface SharedNote {
  version: 1
  title: string
  body: string
  /** JPEGs as base64, by the ID on their "[image:<id>]" line. */
  images: Record<string, string>
}
export interface ShareLink { id: string; key: string }

const fromHex = (hex: string) => Uint8Array.from(hex.match(/../g) ?? [], (h) => parseInt(h, 16))

/** The shared note a page address points at; the key is null if the link was cut short. */
export function parseShareLink(url: URL | Location): { id: string; key: string | null } | null {
  const id = url.pathname.match(/^\/n\/([^/]*)\/?$/)?.[1]
  if (id === undefined) return null
  const key = url.hash.slice(1).toLowerCase()
  return { id: id.toLowerCase(), key: /^[0-9a-f]{32}$/.test(key) ? key : null }
}

export async function decryptNote(data: ArrayBuffer, key: string): Promise<SharedNote> {
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: data.slice(0, 12) }, await crypto.subtle.importKey('raw', fromHex(key), 'AES-GCM', false, ['decrypt']), data.slice(12))
  return JSON.parse(new TextDecoder().decode(plain)) as SharedNote
}

/** The shared note and when its copy is deleted, or null if there's no such note (any more). */
export async function loadSharedNote({ id, key }: ShareLink): Promise<{ note: SharedNote; expires: Date | null } | null> {
  const response = await fetch(`/api/notes?id=${encodeURIComponent(id)}`)
  if (response.status === 404) return null
  if (!response.ok) throw new Error(`loading failed: ${response.status}`)
  const expires = response.headers.get('x-note-expires')
  return { note: await decryptNote(await response.arrayBuffer(), key), expires: expires ? new Date(expires) : null }
}
