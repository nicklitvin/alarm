import { del, list } from '@vercel/blob'
import { isExpired } from './_expiry.js'

// Deletes shared notes once they're 30 days old. Vercel calls it once a day (crons in vercel.json).
// With a CRON_SECRET in the project's environment, only Vercel can; without one, a stranger's call
// does no more than the daily one: it never touches notes that are still good.
export async function GET(request: Request): Promise<Response> {
  const secret = process.env.CRON_SECRET
  if (secret && request.headers.get('authorization') !== `Bearer ${secret}`) return Response.json({ error: 'not allowed' }, { status: 401 })
  let deleted = 0, cursor: string | undefined
  do {
    const page = await list({ prefix: 'notes/', cursor, limit: 1000 })
    const old = page.blobs.filter((b) => isExpired(b.uploadedAt)).map((b) => b.url)
    if (old.length) await del(old)
    deleted += old.length
    cursor = page.hasMore ? page.cursor : undefined
  } while (cursor)
  return Response.json({ deleted }, { headers: { 'cache-control': 'no-store' } })
}
