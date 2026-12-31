# Skip Alarm

A simple, clean iPhone alarm app built with SwiftUI and **AlarmKit**, so alarms ring like the built-in Clock app: full screen on the lock screen, even in Silent mode or a Focus.

## Features

- **Works sideways too.** Turn your iPhone and Alarms shows a grid of cards, each with its time and switch side by side.
- **Alarms for specific days and times.** Pick a time and any set of weekdays, or none for a one-time alarm, and a sound (Default, Chime, Beacon, Pulse, Rise or Bells).
- **Lock screen widget** that shows when your next alarm will go off. It comes in three sizes: rectangular, circular and inline.
- **Heads-up notification before each alarm** (1 hour by default; change it in Alarm settings). It says when the alarm rings. Tap it to open the Alarms tab, where a **Skip** button is waiting, or touch and hold it and tap **Skip Alarm**. Swiping the notification away never cancels anything. The next ring still happens as normal.
- **Skip in the app.** From 12 hours before an alarm (Alarm settings → Show Alarm: any number of hours from 1 to 24), a card at the top of the Alarms tab has a **Skip** button (the widgets offer it too). Once skipped, the card goes away.
- **Timers tab.** Your running timers, and a **Stopwatch** (button next to New Timer) with laps that keeps counting while the app is closed. **New Timer** opens a sheet with hour, minute and second wheels, three one-tap quick times (5, 10 and 15 min to start; change them in Timer settings, or turn on **Use Recent Times** to get your last three times instead), and a label. Timers ring through Silent mode and show a countdown on the lock screen and in the Dynamic Island, with Pause and Cancel buttons.
- **Weekly reminder.** If you haven't opened the app in a week, a notification asks if you have anything new to add (at most one a week, and 8 in a row). Turn it off in To-Do settings. It's scheduled on the device by `App/Services/WeeklyNudge.swift`.
- **To-Do tab.** Add a to-do and tap a suggested time ("In 1 hour", "Tonight", "Tomorrow morning", …) or pick a custom time and date. Under the deadline, three one-tap quick times (8 AM, 2 PM and 9 PM to start) can be changed in To-Do settings. Tap **New To-Do** to open a sheet like Add Alarm: title, details and an optional deadline, then **Add To-Do**. Edit any to-do right in the list (Return in the details starts a new line), and tap 📅 for the deadline (your quick times, or any date and time). You get a notification at the deadline with **Mark as Done**, **Remind Me in 1 Hour** and **Remind Me Tomorrow** buttons. To-dos are one simple list: press and hold one and drag it to rearrange. New to-dos slot in by deadline. Completed ones sit in a compact list at the bottom.
- **Notes tab.** Searchable notes. Inside a note: **Undo** and **Redo** (always at the top; `NoteHistory`), and a **⋯** menu with **Copy**, **Cut** (everything below the title), **Clear** (removes the text, keeps the title) and **Delete**. The list button makes a numbered list, a bulleted list (or type "- ") or a checklist (tap a box to check it off); Return starts the next item, and Backspace right after a bullet, number or checkbox removes it. **Sections** (list button → Section, or type "/section", or "```" and Return): a light gray rounded box with a copy button in its top-right corner that copies just what's inside. Swipe a section left to delete it, or select it (Backspace at its start, or click its edge on the Mac) and press Delete. **Links**: a pasted or typed web address (once you type a space or Return after it) becomes a blue **link**; tap it to open the page. Select any text and pick **Make Link** for addresses that weren't spotted; on a link, the menu has **Open Link**, **Copy Link** and **Remove Link**. Copying gives the full address. To-dos work the same way (`Shared/LinkText.swift`). **Paste pictures** right into a note: each sits on a line of its own, full width, and Backspace on the line below removes it. Pin notes to the top (swipe right) and sort by date edited, date created or title. Search shows the text around each match, highlighted, and forgives small typos when nothing matches exactly (`NoteSearch`). Deleted notes wait in Notes settings → Recently Deleted for 30 days.
- **Calculator tab.** A pocket calculator in the app's style: digits on white cards, orange operators, and the sum so far above the number ("12 + 3 ×"). × and ÷ go before + and −, = again repeats the last step, % works like a shop calculator (50 + 10% = 55), and ⌫ removes the last digit. The copy button next to the gear (or touch and hold the number) copies the result. On iPad and the Mac you can type on the keyboard. The logic is `App/Calculator/Calculator.swift`.
- **Widgets.**
  - **Up Next:** home screen (medium, large) and lock screen. Your next alarm sits on top with a **Skip** button from 12 hours before it rings (change it in Alarm settings → Show Alarm), followed by your to-dos in the To-Do tab's order. Timers aren't listed: they count down on the lock screen and in the Dynamic Island. Tap anything to open its tab, or tap a to-do's circle to check it off. The title shows how many to-dos you have.
  - **Next Alarm:** home screen (small: the next alarm with a full-width **Skip** button) and lock screen (circular, rectangular, inline; zzz until the alarm is within the Show Alarm window). Tap it to open the Alarms tab.
- **Settings per tab.** The gear next to each tab's title opens that tab's settings: when to get alarm heads-ups and to-do reminders, your to-do quick times, and how to sort notes. Then come the same headings on every tab: **Appearance** (System, Light or Dark, for the whole app), **Your Data** (backups, and **Delete All** for that tab), **Ads**, and **About** (About & Updates, the privacy policy and Contact Support).
- **Updates and patch notes.**
  - The app checks the App Store for a newer version and offers to open it there. A copy installed from Xcode isn't on the App Store, so it just says so.
  - Open any tab's settings → **About & Updates** to see your version and the patch notes for every release.
  - A "What's New" screen appears the first time you open a new version.

## Requirements

- Xcode 26 or later
- iOS 26 or later on a real iPhone (AlarmKit alarms don't ring in the Simulator)
- For the Mac app: macOS 26 or later on an Apple silicon Mac (pick **My Mac (Mac Catalyst)** as the run destination)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project

## Getting started

1. Create `Config/Signing.local.xcconfig` (ignored by git, so updates never touch it) with:
   ```
   DEVELOPMENT_TEAM = ABCDE12345          // your Apple Developer Team ID (Xcode → Settings → Accounts)
   APP_BUNDLE_ID = com.yourname.alarm     // something unique; the widget ID and App Group follow it
   ```
   **Every build must use the same team and bundle ID as the copy on your phone.** Your data lives
   in the App Group `group.<bundle ID>`; a build with a different team or bundle ID (or without
   the App Group) can't see it, opens empty, and its widgets stop updating. To check a build:
   `codesign -d --entitlements - Skip Alarm.app` must list `group.<bundle ID>` under
   `com.apple.security.application-groups` (the widget too).
2. Generate the project and open it:
   ```sh
   brew install xcodegen
   xcodegen generate
   open Alarm.xcodeproj
   ```
3. Select the **Alarm** scheme and your iPhone, then run.
4. When asked, allow **Alarms** and **Notifications**.
5. To add widgets:
   - **Home screen:** long-press an empty spot → **Edit** → **Add Widget** → **Alarm**.
   - **Lock screen:** long-press the lock screen → **Customize** → **Lock Screen** → tap the widget area → **Alarm**.

## How it works

| Piece | File |
| --- | --- |
| Alarm model and next-ring math (shared with widget) | `Shared/AlarmItem.swift` |
| Storage in the App Group (shared with widget) | `Shared/AlarmStorage.swift` |
| Which system alarms should exist | `App/Services/AlarmPlan.swift` |
| Syncs that plan to AlarmKit | `App/Services/AlarmKitScheduler.swift` |
| Re-syncs when an alarm's Stop is tapped | `App/Services/StopAlarmIntent.swift` |
| Background refresh after a dismissed ring | `App/Services/BackgroundRefresh.swift` |
| Heads-up notifications and the Skip action | `App/Services/NotificationScheduler.swift` |
| App state; every change syncs AlarmKit, notifications and widget | `App/Services/AlarmController.swift` |
| Alarms UI | `App/Views/` |
| Timers (AlarmKit countdowns) and their tab | `App/Timers/` |
| Lock screen / Dynamic Island timer Live Activity | `Widget/TimerLiveActivity.swift` |
| To-dos: model, storage, reminders, widget toggle (shared with widget) | `Shared/TodoItem.swift`, `Shared/TodoReminders.swift`, `Shared/TodoIntents.swift` |
| To-Do tab and suggested times | `App/Todos/` |
| Up Next widget (what's relevant now) | `Shared/UpNext.swift`, `Widget/UpNextWidget.swift` |
| Notes tab | `App/Notes/` |
| Sections in notes: the lines between two hidden "```" lines (`NoteSections`), drawn as a box with a copy button by the editor | `App/Notes/NoteSections.swift`, `App/Notes/NoteBodyEditor.swift` |
| Pictures in notes: a hidden "[image:<id>]" line in the text (`NoteImageText`), the file in the App Group (`NoteImageStore`), drawn over its line by the editor | `App/Notes/Note.swift`, `App/Notes/NoteImageStore.swift`, `App/Notes/NoteBodyEditor.swift` |
| Version check, What's New, patch notes | `App/About/`, `CHANGELOG.json` |
| Lock screen widget | `Widget/NextAlarmWidget.swift` |
| Alarm sounds (made by `Tools/make_sounds.py`) | `Shared/AlarmSound.swift`, `App/Sounds/` |

**Opening a tab from another app.** Skip Alarm opens `alarmapp://alarms`, `alarmapp://timers`,
`alarmapp://todos` and `alarmapp://notes` (plus `alarmapp://new-note` and `alarmapp://new-timer`),
e.g. from a Mac app with `NSWorkspace.shared.open(URL(string: "alarmapp://notes")!)`.

**Skipping one ring of a repeating alarm.** Each weekday of an alarm is its own weekly system alarm. AlarmKit can't skip a single occurrence, so when you dismiss Friday's ring, only Friday is touched: it's swapped for a one-time alarm next Friday, and Mon–Thu are left alone. The weekly Friday alarm comes back the first time any app code runs after the dismissed time:

- iOS gives the app background time, which it requests for 1 minute after the dismissed ring.
- You tap **Stop** on any of the app's alarms. This includes next Friday's one-time alarm itself, so restoring never depends on opening the app.
- You open the app or use a notification action.

**Skipping a one-time alarm** simply turns it off.

## Your data: backups and Recently Deleted

Everything is saved in the App Group's shared storage (`AlarmStorage.defaults`), which the widgets
read too. To make sure an update can never lose it:

- **Backups** (`App/Services/DataBackup.swift`, `App/Services/Backups.swift`): every change is copied
  into a backup file for the day; nothing older than 14 days is kept, both in the app's own container and in
  the App Group container. If everything suddenly empties, the previous copy is kept aside.
- **Automatic restore**: at launch, if the storage has never been used (no data, not marked) but a
  backup has data, the backup is put back. A reinstall or a copy signed without the App Group would
  otherwise open empty.
- **Restore by hand**: Settings → Backups lists every backup ("3 alarms · 8 to-dos
  · 5 notes") and restores one (what you have is backed up first).
- Backups hold the notes' text; pasted pictures are files in the App Group's `NoteImages` folder
  (not in the backups). Pictures no note uses any more are removed at launch.
- **Notes: Recently Deleted**: deleted notes (and Delete All Notes) wait 30 days before they're
  removed for good, and can be recovered from Notes settings → Recently Deleted (`NotesTrash` in `App/Notes/Note.swift`).

When building for TestFlight or the App Store, keep the same bundle ID, team and App Group
(`group.<bundle ID>`), or the new build can't see the data saved by the old one.

## Mac and iPad

The same target runs on iPad and, through Mac Catalyst, as a Mac app (same bundle ID and App Group,
so it shares data with its own widgets). In a wide window the tab bar becomes a sidebar
(`.sidebarAdaptable`) and each tab switches to a wide layout when the horizontal size class is
regular: Alarms as a grid of cards, Timers with the stopwatch in its own column and timers as cards,
To-Do in two columns (your to-dos and Completed | Deadlines), Notes with the list beside the open
note. The Mac window has a minimum size of 820 × 560
(`MacWindow` in `App/RootView.swift`). The Mac build uses its own entitlements
(`App/Alarm-Mac.entitlements`, `Widget/AlarmWidget-Mac.entitlements`) for the sandbox and network.

**Uploading the Mac app.** `.github/workflows/mac-app-store.yml` archives the Mac Catalyst build and
uploads it to App Store Connect (TestFlight for Mac) on every push to main that changes the app,
next to the iPhone upload (`testflight.yml`). It needs Mac Catalyst App Store profiles for the app
and widget and a Mac Installer Distribution certificate; the top of the file lists them, and a run
that's missing one says which.

**Menu bar item.** On the Mac, Skip Alarm puts a ⏰ in the menu bar (next to the battery). Its menu
shows the next alarm and how many to-dos are open, and opens any tab. Mac Catalyst
can't use AppKit, so the item is a small AppKit bundle (`MenuBar/AlarmieMenuBar.swift`, target
`AlarmieMenuBar`) embedded in the Mac build's PlugIns folder and loaded at launch by
`App/Services/MenuBarBridge.swift`; its items open Skip Alarm's own `alarmapp://` links.

**Quick launcher.** Settings → Mac → Show Quick Launcher puts a small round blob above every window,
other apps included (an `NSPanel` at the status-bar level, on all Spaces and over full-screen apps,
brought back to the front when Skip Alarm goes to the background; `MenuBar/QuickLauncher.swift`). Drag
it anywhere (the spot is remembered); its four icons open Alarms, Timers, Notes or To-Do, and the
hub in the middle spins it.

**Alarms and timers on the Mac.** AlarmKit and ActivityKit don't build for Mac Catalyst, so that
code is compiled out of the Mac build (`#if !targetEnvironment(macCatalyst)`). On the Mac,
`AlarmKitScheduler` schedules each planned alarm (same `AlarmPlan`, including a dismissed ring) as a
time-sensitive notification with the alarm's sound, and timers end with a notification
(`MacTimers` in `TimerController.swift`); there are no Live Activities. A sleeping Mac won't wake up
for these, so the iPhone remains the alarm clock.

## Website

`web/` is Skip Alarm's website on Vercel: the home page with the App Store button, support, the privacy policy, and shared notes. It isn't part of the app. See [web/README.md](web/README.md).

## Versions and updates

- `CHANGELOG.json` lists every version with its patch notes, newest first. It's bundled into the app for the patch notes and What's New screens.
- To release: bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`, add a matching entry at the top of `CHANGELOG.json`, then push. Every push that changes the app is built and uploaded to TestFlight, from any branch. The App Store only changes when you run the App Store workflow by hand. `./Tests/run.sh` fails if the two don't match.
- The app checks at launch and when it comes to the foreground, at most every 6 hours, or straight away with **Check for Updates** on the About screen.
- Updates are found with Apple's App Store lookup service, using the app's bundle ID. When a newer version is listed, the app shows its App Store release notes with an **Update in App Store** button. iOS also installs App Store updates by itself if automatic updates are on.

## Tests

The scheduling and date logic can be tested without Xcode:

```sh
./Tests/run.sh
```

## Notes

- Each repeating alarm uses one pending notification per weekday. iOS allows 64 pending notifications per app, which is plenty for normal use.
- The heads-up notification is Time Sensitive, so it gets through most Focus modes.

### Publishing on the App Store

`.github/workflows/app-store.yml` (Actions → App Store → Run workflow) draws the
screenshots in every language (`AppStore/pictures.mjs`, words in `AppStore/pictures.json`), fills in the App Store listing from
`AppStore/<language>` (free, all countries, released as soon as Apple approves it) and, with **submit**
checked, sends the version in `project.yml` to App Review. The privacy policy and support page are
`PRIVACY.md` and `SUPPORT.md` (the listing links to their web pages, `web/public/privacy.html` and `support.html`: change both). The run summary lists what's left on the App Store Connect website:
App Privacy can only be set there (see "Usage counts" and "Ads" below for what to declare).
The listing is in 21 languages and regions, for the countries with the most App Store downloads. `en-US` is the source; a
folder without a file uses the English one. Each has its own keywords, picked from what the App Store's search field suggests
in that country (`https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints?clientApplication=Software&term=…` with
an `X-Apple-Store-Front` header). Limits: name and subtitle 30 characters, keywords 100, promotional text 170. When the English
listing changes, change the others too. The app itself is in English, and each translated description says so.

`.github/workflows/screenshots.yml` photographs the app's real screens in the Simulator (`AppStore/screenshots.sh`; download
the "raw" artifact): compare them when the app's look changes, so the drawn pictures stay true to it.

`node AppStore/header.mjs` draws the picture for the top of the product page and for search results (iOS 27
and later), one per language, into `AppStore/header/` (not committed). Nothing uploads it: add it by hand in App Store Connect.

## Usage counts (Mixpanel)

`Analytics.tap(.someButton)` counts a tap on a button. The names are fixed (`App/Services/AnalyticsEvent.swift`),
so nothing typed or chosen can be sent (feedback, below, is the one exception). Taps go to the "Swiss Alarm" Mixpanel project in batches and wait on
the device while offline. Debug builds and screenshot runs send nothing.

## Asking for a review

"Enjoying Skip Alarm?" (`App/Review`) comes up after three good moments (an alarm or timer stopped, a note written),
at least 30 seconds after the last one (10 minutes after an alarm), once the app has been left alone for 8 seconds with
nothing open. Not in the first 3 days, at most every 4 months, three times ever, and never again after a yes.
**Yes** shows Apple's own rating pop-up, which never appears in TestFlight. **Not Really** opens a box whose text goes to
Mixpanel as "Review: Feedback Sent" (`message`, plus `message_2`… past Mixpanel's 255 bytes).

App Review Guideline 3 bans filtering who gets to review, so that box also links to the App Store review page: keep it.
**Contact Support** in every tab's settings opens the same kind of box; its text arrives as "Support: Message Sent". The message can
hold an email address, if someone wants a reply. To answer, write to that address.

Before the first App Store release with this (1.55.1), add **Customer Support** (analytics, not linked, no tracking) to App Privacy.
`.github/workflows/review-test.yml` taps through it in the Simulator and keeps the pictures.

## Extra Tabs, ads and Remove Ads

The free app is just Alarms, without a tab bar. `Purchases` (`App/Ads`) has two non-consumable in-app purchases: **Remove Ads**
(`com.nicklitvin.alarm.removeads`, $1.99) and **Extra Tabs** (`com.nicklitvin.alarm.extratabs`, $1.99), which adds the
Timers, To-Do, Notes and Calculator tabs. Neither includes the other. `ExtraTabsStrip`, a line under New Alarm, opens `ExtraTabsView`,
which sells the tabs. Without them, links to the other tabs open it too, the Up Next widget is locked, and to-do and weekly reminders stop.
`-AlarmieScreenshots -AlarmieFree` shows the free app. `.github/workflows/purchases.yml` checks or creates the purchases.

`AdSlot` (`App/Ads`) puts an AdMob native ad, drawn as a rounded card, above the big button on Alarms, Timers, To-Do and Notes. The small
**Remove Ads** button on it opens the payment sheet.
The AdMob app and native ad unit IDs are in `App/Info.plist`. Debug and TestFlight builds show Google's test ads, since
tapping your own live ads can get an AdMob account suspended. The Mac app has no ads.

App Privacy (set December 26, 2026) covers both the ads and the button counts, from the SDK's own privacy manifest:
Coarse Location, Device ID, Product Interaction and Advertising Data are linked to the user; Crash, Performance and Other
Diagnostic Data are not. Nothing is used for tracking, since the app never asks for the advertising ID; that answer has to
change if it ever does. The first in-app purchases have to be in the same review submission as an app version. Their review
pictures come from `.github/workflows/purchase-screenshot.yml`.

`AdConsent` asks for consent before any ads load in the EU, UK and Switzerland, with the message set up in AdMob under
Privacy & messaging. No ads load anywhere while that message is unpublished. `web/public/app-ads.txt` only counts once the
App Store listing's marketing URL is the website's address. Once the app is live, link its App Store listing in AdMob.
