# Alarm app — notes for contributors

SwiftUI iOS 26 app (AlarmKit, WidgetKit). The Xcode project is generated
from `project.yml` with XcodeGen; it is not committed.

The app is called **Skip Alarm** (formerly Swiss Alarm, and Alarmie before that). Use Skip Alarm in
all new text; old changelog entries keep the name they shipped with.

## Releasing a change (every user-facing change)

1. Bump `MARKETING_VERSION` (semver: patch for fixes, minor for features) and increment
   `CURRENT_PROJECT_VERSION` by 1 in `project.yml`.
2. Add a new entry at the top of `CHANGELOG.json` with the same `version` and `build`, today's
   `date` (YYYY-MM-DD), a short `title`, and `notes` written for the user (plain language, what
   they can now do — not implementation details).
3. Run `./Tests/run.sh` — it fails if `project.yml` and `CHANGELOG.json` disagree.

Every push that changes the app, on any branch, goes to TestFlight by itself (`testflight.yml`). Never run the
App Store workflow, submit for review or change the store listing unless the user explicitly says to release
to the App Store: that is always their call.

`CHANGELOG.json` is bundled into the app for patch notes and What's New. Update checks use the App
Store (iTunes lookup by bundle ID), so a version only counts as "available" once it's on the App Store.

## Tests

`./Tests/run.sh` compiles the Foundation-only logic (scheduling, parsing, matching, versioning)
with plain `swiftc` and runs it; it works on Linux too. Keep new pure logic in files that only
import Foundation so it can be added there.

## Website (`web/`)

The home page, support page, privacy policy and shared notes, deployed on Vercel. It is not part of the
Xcode build. Shared notes are read by `web/src/logic/`, which mirrors the Swift code: when a note's
format changes, update it and check that `cd web && npm run build` passes.
