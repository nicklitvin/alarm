import { get, put } from '@vercel/blob'
import { expires, isExpired } from './_expiry.js'

// Shared notes ("Share Link" in a note's menu). The app encrypts the note before it's sent, and the
// key is only in the link's "#…" part, which browsers never send: this server can't read the notes.
// Notes are kept for 30 days: cleanup.ts deletes them, and until it has run they're already refused here.
// Needs a private Vercel Blob store connected to the project (see web/README.md).

/** Vercel functions take and return at most 4.5 MB. */
const MAX_BYTES = 4_400_000
const path = (id: string) => `notes/${id}`

/** Saves an encrypted note and returns its ID. */
export async function POST(request: Request): Promise<Response> {
  if (Number(request.headers.get('content-length') ?? 0) > MAX_BYTES) return Response.json({ error: 'too large' }, { status: 413 })
  const data = Buffer.from(await request.arrayBuffer())
  if (data.length > MAX_BYTES) return Response.json({ error: 'too large' }, { status: 413 })
  // Nothing real is shorter than the encryption's own 28 bytes.
  if (data.length <= 28) return Response.json({ error: 'empty' }, { status: 400 })
  const id = crypto.randomUUID().replaceAll('-', '')
  await put(path(id), data, { access: 'private', addRandomSuffix: false, contentType: 'application/octet-stream' })
  return Response.json({ id }, { status: 201 })
}

/** The encrypted note: /api/notes?id=… */
export async function GET(request: Request): Promise<Response> {
  const id = new URL(request.url).searchParams.get('id') ?? ''
  if (!/^[0-9a-f]{32}$/.test(id)) return Response.json({ error: 'not found' }, { status: 404 })
  const found = await get(path(id), { access: 'private' })
  if (!found || found.statusCode !== 200) return Response.json({ error: 'not found' }, { status: 404 })
  if (isExpired(found.blob.uploadedAt)) return Response.json({ error: 'not found' }, { status: 404 })
  return new Response(found.stream, {
    headers: { 'content-type': 'application/octet-stream', 'cache-control': 'private, max-age=3600', 'x-content-type-options': 'nosniff', 'x-note-expires': expires(found.blob.uploadedAt).toISOString() },
  })
}
