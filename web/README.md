# Alarm — web UI preview

A browser copy of the iOS app's screens, for reviewing design without building in Xcode.

- **Not part of the app.** The iOS project only builds `App/`, `Shared/` and `CHANGELOG.json`; this folder is never included.
- **Nothing real happens.** Alarms and timers never ring, nothing sends notifications, and the assistant is a canned stand-in that understands a few example requests.
- Everything you change is saved in your browser (use **Reset demo data** to start over).
- The About & Updates screen shows the real patch notes from `../CHANGELOG.json`.

## Run locally

```sh
cd web
npm install
npm run dev        # http://localhost:5173
```

## Deploy on Vercel

1. In Vercel, **Add New → Project** and import this GitHub repo.
2. Set **Root Directory** to `web`. Vercel detects Vite; `vercel.json` sets the build to `npm run build` with output `dist`.
3. Leave **Include files outside the root directory in the Build Step** on (the default). The About screen reads `../CHANGELOG.json`.
4. Deploy. Every push to `main` redeploys.

## Shared notes

Share Link in a note (in the app and in this preview) saves an encrypted copy through `api/notes.ts`,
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

## Keeping it in sync

The logic in `src/logic/model.ts` mirrors the Swift code (next ring, repeat summaries, deadline suggestions, Up Next ranking).
When the app's UI or behaviour changes, update the matching screen in `src/tabs/` or `src/components/`.
