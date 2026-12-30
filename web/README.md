# Skip Alarm — website

https://alarm-five-theta.vercel.app: a one-screen home page with the App Store button (`index.html`, `src/home.css`),
the support page and privacy policy (`public/`), and the page that shows a shared note (`note.html`, `src/note.tsx`).
It isn't part of the app.

`public/phone.webp` is the phone from the first App Store screenshot (`iphone/01-skip.png`).

## Run locally

```sh
cd web
npm install
npm run dev        # http://localhost:5173
```

## Deploy on Vercel

1. In Vercel, **Add New → Project** and import this GitHub repo.
2. Set **Root Directory** to `web`. Vercel detects Vite; `vercel.json` sets the build to `npm run build` with output `dist`.
3. Deploy. Every push to `main` redeploys.

## Shared notes

Share Link in a note in the app saves an encrypted copy through `api/notes.ts`,
and `/n/<id>#<key>` shows it. The key is only in the link, so the server can't read the note.

- **Storage:** in Vercel, open the project's **Storage** tab, create a **Blob** store with **Private**
  access, connect it to the project, and redeploy. Until then sharing shows an error.
- **Kept for 30 days:** `api/cleanup.ts` deletes older notes, once a day (`crons` in `vercel.json`; it runs on the
  production deployment, and shows under **Settings → Cron Jobs**). `api/notes.ts` refuses them from day 30 on, even
  before that. The number is in `api/_expiry.ts`; the app, the privacy policy and support page mention it too.
  Optional: a `CRON_SECRET` environment variable, so that only Vercel can start the cleanup.
- **Opening in the app:** `public/.well-known/apple-app-site-association` lists the app's team and
  bundle ID. The App ID needs the **Associated Domains** capability, and its profiles have to be
  regenerated after turning it on.
- **New web address?** Change it in `App/Notes/NoteShare.swift` and both `App/*.entitlements`.
- `npm run dev` doesn't run `api/`; use `vercel dev` to try sharing locally.
