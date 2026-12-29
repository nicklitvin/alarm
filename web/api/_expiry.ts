/** How long a shared note is kept. The app and the privacy policy say 30 days too. */
const KEEP_DAYS = 30

export const expires = (uploadedAt: Date) => new Date(uploadedAt.getTime() + KEEP_DAYS * 86_400_000)
export const isExpired = (uploadedAt: Date, now = Date.now()) => expires(uploadedAt).getTime() <= now
