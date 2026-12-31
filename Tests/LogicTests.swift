import Foundation

var failures = 0
enum TodoStorageProbe {
    static func count(_ defaults: UserDefaults) -> Int {
        guard let data = defaults.data(forKey: "todos.v1") else { return 0 }
        return ((try? JSONDecoder().decode([TodoItem].self, from: data)) ?? []).count
    }
}

func todoTitlesInOrder(_ items: [UpNextItem]) -> [String] {
    items.compactMap { if case .todo(let t) = $0.kind { return t.title } else { return nil } }
}

func check(_ cond: Bool, _ msg: String, line: Int = #line) {
    if cond { print("✓ \(msg)") } else { failures += 1; print("✗ \(msg) (line \(line))") }
}
let cal = Calendar.current
func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int, _ min: Int) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: day, hour: h, minute: min))!
}
let fmt = DateFormatter(); fmt.dateFormat = "EEE yyyy-MM-dd HH:mm zzz"
func s(_ d: Date?) -> String { d.map(fmt.string) ?? "nil" }

// Mon–Fri 7:00. Fri Oct 30 2026, 06:30 (US DST ends Sun Nov 1).
var a = AlarmItem(hour: 7, minute: 0, label: "Gym", weekdays: Weekday.workdays)
let now = d(2026, 10, 30, 6, 30)
check(Weekday(date: now) == .friday, "Oct 30 2026 is a Friday")
let next = a.nextFireDate(after: now)
check(next == d(2026, 10, 30, 7, 0), "next fire is today 7:00 → \(s(next))")
check(a.repeatSummary == "Weekdays", "repeat summary Weekdays")

// Dismiss Friday's ring.
a.skippedOccurrence = next
let afterSkip = a.upcomingFireDates(after: now, limit: 3)
check(afterSkip == [d(2026, 11, 2, 7, 0), d(2026, 11, 3, 7, 0), d(2026, 11, 4, 7, 0)],
      "after skip: Mon/Tue/Wed (across DST) → \(afterSkip.map(s))")
check([a].nextFire(after: now)?.date == d(2026, 11, 2, 7, 0), "widget next fire honors skip")

// Plan while skip active: each day is its own weekly alarm; only Friday is swapped for next Friday.
func kinds(_ plan: [UUID: PlannedAlarm]) -> (weekly: Set<Weekday>, once: [Date]) {
    var w = Set<Weekday>(), o: [Date] = []
    for p in plan.values {
        switch p.kind { case .weekly(let day): w.insert(day); case .once(let dt): o.append(dt) }
    }
    return (w, o.sorted())
}
let normalPlan = AlarmPlan.make(for: [AlarmItem(id: a.id, hour: 7, minute: 0, label: "Gym", weekdays: Weekday.workdays)], now: now)
check(normalPlan.count == 5 && kinds(normalPlan).weekly == Weekday.workdays, "no skip: one weekly alarm per day (5)")

let plan = AlarmPlan.make(for: [a], now: now)
let k = kinds(plan)
check(k.weekly == [.monday, .tuesday, .wednesday, .thursday], "skip Friday: Mon–Thu weekly alarms untouched")
check(k.once == [d(2026, 11, 6, 7, 0)], "skip Friday: single one-off next Friday 7:00 local (post-DST) → \(k.once.map(s))")
check(Set(plan.keys).subtracting(normalPlan.keys).count == 1, "skip changes exactly one system alarm")
check(AlarmPlan.nextRestoreDate(for: [a], now: now) == d(2026, 10, 30, 7, 1), "background refresh requested 1 min after the skipped ring")

// Restore path 1: something runs right after the skipped ring (background refresh, app open, other alarm stopped).
let afterSkippedRing = d(2026, 10, 30, 7, 1)
check(Set(AlarmPlan.make(for: [a], now: afterSkippedRing).keys) == Set(normalPlan.keys), "after skipped ring passes: back to all 5 weekly alarms (same IDs as before)")
check(AlarmPlan.nextRestoreDate(for: [a], now: afterSkippedRing) == nil, "no further background refresh needed")

// Restore path 2: nothing ran all week; the one-off rings next Friday and its Stop intent re-syncs.
let afterReplacementStopped = d(2026, 11, 6, 7, 2)
check(Set(AlarmPlan.make(for: [a], now: afterReplacementStopped).keys) == Set(normalPlan.keys), "stopping next Friday's one-off restores weekly Friday")
var restored = a; restored.skippedOccurrence = nil
check(restored.nextFireDate(after: afterReplacementStopped) == d(2026, 11, 9, 7, 0), "and the alarm carries on Monday as normal")

// Stable IDs.
check(Set(AlarmPlan.make(for: [a], now: now).keys) == Set(plan.keys), "IDs stable across syncs")
var withSound = a
withSound.sound = .chime
check(Set(AlarmPlan.make(for: [withSound], now: now).keys).isDisjoint(with: Set(AlarmPlan.make(for: [a], now: now).keys)), "changing the sound reschedules the alarm")
var renamed = a; renamed.label = "Run"
check(Set(AlarmPlan.make(for: [renamed], now: now).keys).isDisjoint(with: plan.keys), "rename → new IDs")
check(plan.keys.allSatisfy { $0.uuidString.dropFirst(14).first == "5" }, "UUID version nibble set")

// Skip the only day of a single-day alarm.
var sat = AlarmItem(hour: 9, minute: 30, weekdays: [.saturday])
sat.skippedOccurrence = sat.nextOccurrence(after: now)
let plan3 = AlarmPlan.make(for: [sat], now: now)
check(plan3.count == 1 && plan3.values.first?.kind == .once(d(2026, 11, 7, 9, 30)), "single-day alarm skip → one one-off next week")
check(sat.nextFireDate(after: now) == d(2026, 11, 7, 9, 30), "Sat alarm next after skip = Nov 7 → \(s(sat.nextFireDate(after: now)))")

// One-time alarm.
var once = AlarmItem(hour: 5, minute: 15)
once.oneTimeDate = AlarmItem.nextTime(hour: 5, minute: 15, after: now)
check(once.oneTimeDate == d(2026, 10, 31, 5, 15), "one-time 5:15 → tomorrow")
check(once.repeatSummary == "Once", "once summary")
check(AlarmPlan.make(for: [once], now: now).values.first?.kind == .once(d(2026, 10, 31, 5, 15)), "one-time planned as fixed")
check(AlarmPlan.make(for: [once], now: d(2026, 10, 31, 6, 0)).isEmpty, "one-time in past not planned")
check(once.upcomingFireDates(after: now, limit: 5).count == 1, "one-time yields single fire")
var off = a; off.isEnabled = false
check(AlarmPlan.make(for: [off], now: now).isEmpty && off.nextFireDate(after: now) == nil, "disabled alarm ignored")

// Merged upcoming fires (widget timeline).
let fires = [a, once, sat].upcomingFires(after: now, limit: 4).map(\.date)
check(fires == [d(2026, 10, 31, 5, 15), d(2026, 11, 2, 7, 0), d(2026, 11, 3, 7, 0), d(2026, 11, 4, 7, 0)],
      "merged upcoming fires → \(fires.map(s))")

// Formatting.
check(TimeFormat.string(hour: 0, minute: 5) == "12:05 AM" || TimeFormat.string(hour: 0, minute: 5) == "00:05", "time format → \(TimeFormat.string(hour: 0, minute: 5))")
check(TimeFormat.dayDescription(for: d(2026, 10, 31, 1, 0), relativeTo: now) == "Tomorrow", "Tomorrow")
check(TimeFormat.dayDescription(for: d(2026, 11, 2, 7, 0), relativeTo: now) == "Monday", "weekday name")
check(TimeFormat.countdown(from: now, to: d(2026, 10, 30, 13, 42)) == "7h 12m", "countdown → \(TimeFormat.countdown(from: now, to: d(2026, 10, 30, 13, 42)))")

// Codable round trip.
let data = try! JSONEncoder().encode([a, once])
check(try! JSONDecoder().decode([AlarmItem].self, from: data) == [a, once], "Codable round trip")

// Timer formatting.
check(TimeFormat.clock(65) == "1:05" && TimeFormat.clock(3723) == "1:02:03" && TimeFormat.clock(0) == "0:00", "clock format")
check(TimeFormat.durationName(300) == "5 minutes" && TimeFormat.durationName(5400) == "1 hour 30 minutes" && TimeFormat.durationName(61) == "1 minute 1 second", "duration names")
check(TimeFormat.compactDuration(300) == "5 min" && TimeFormat.compactDuration(3600) == "1 hr" && TimeFormat.compactDuration(30) == "30 sec", "preset labels")

let thu = d(2026, 11, 12, 15, 0)   // Thursday 3 PM
check(Weekday(date: thu) == .thursday, "Nov 12 2026 is Thursday")

// Deadline suggestions.
let sugThu = DueSuggestions.make(now: thu).map(\.title)
check(sugThu == ["In 1 hour", "This evening", "Tonight", "Tomorrow morning", "This weekend"], "suggestions Thu 3 PM → \(sugThu)")
let sugMorning = DueSuggestions.make(now: d(2026, 11, 13, 8, 7))
check(sugMorning.map(\.title) == ["In 1 hour", "This afternoon", "This evening", "Tonight", "Tomorrow morning", "Next week"], "suggestions Fri 8 AM → \(sugMorning.map(\.title))")
check(sugMorning.first?.date == d(2026, 11, 13, 9, 10), "in 1 hour rounds up to 5 min → \(s(sugMorning.first?.date))")
let sugLate = DueSuggestions.make(now: d(2026, 11, 12, 22, 0)).map(\.title)
check(sugLate == ["In 1 hour", "Tomorrow morning", "Tomorrow evening", "This weekend"], "suggestions late → \(sugLate)")

// To-dos.
var t1 = TodoItem(title: "A", due: d(2026, 11, 13, 9, 0)), t2 = TodoItem(title: "B", due: d(2026, 11, 12, 16, 0))
let t3 = TodoItem(title: "C"); var t4 = TodoItem(title: "D", due: d(2026, 11, 12, 10, 0)); t4.setDone(true)
check([t1, t3, t4, t2].sortedForDisplay.map(\.title) == ["B", "A", "C", "D"], "todo sort: due soonest, no deadline, done last")
check(t2.isOverdue(at: d(2026, 11, 12, 16, 1)) && !t4.isOverdue(at: thu) && !t3.isOverdue(at: thu), "overdue logic")
t1.setDone(true); check(t1.completedAt != nil, "completedAt set"); t1.setDone(false); check(t1.completedAt == nil, "completedAt cleared")
check(TimeFormat.dueDescription(d(2026, 11, 12, 17, 0), relativeTo: thu) == "5:00 PM", "due today")
check(TimeFormat.dueDescription(d(2026, 11, 13, 9, 0), relativeTo: thu) == "Tomorrow 9:00 AM", "due tomorrow")
check(TimeFormat.dueDescription(d(2026, 11, 16, 9, 0), relativeTo: thu) == "Mon 9:00 AM", "due this week")
check(TimeFormat.dueDescription(d(2026, 12, 1, 9, 0), relativeTo: thu) == "Dec 1, 9:00 AM", "due later")
check(TimeFormat.dueDescription(d(2026, 11, 11, 9, 0), relativeTo: thu) == "Yesterday 9:00 AM", "overdue yesterday")
_ = t2; t2.title = "B"

// Versioning.
check(AppVersion("1.10.0")! > AppVersion("1.9.2")!, "1.10.0 > 1.9.2")
check(AppVersion("1.5")! == AppVersion("1.5.0")! && AppVersion("v2.0")! > AppVersion("1.99.99")!, "1.5 == 1.5.0, v-prefix")
check(AppVersion("1.5.1")! > AppVersion("1.5")! && AppVersion("abc") == nil && AppVersion("") == nil, "patch bump, invalid")
check(Set([AppVersion("1.5")!, AppVersion("1.5.0")!]).count == 1, "hash agrees with ==")

let sample = try! Changelog.decode(Data("""
{"releases":[{"version":"1.2.0","date":"2026-01-02","notes":["b"]},{"version":"1.10.0","date":"2026-02-01","title":"Big","notes":["c"]},{"version":"1.0.0","date":"2025-12-01","notes":["a"]}]}
""".utf8))
check(sample.releases.map(\.version) == ["1.10.0", "1.2.0", "1.0.0"], "changelog sorted newest first")
check(sample.releases(newerThan: AppVersion("1.2.0")!).map(\.version) == ["1.10.0"], "pending releases")
check(sample.releases(after: AppVersion("1.0.0")!, upTo: AppVersion("1.10.0")!).map(\.version) == ["1.10.0", "1.2.0"], "what's new range")
let remoteSample = Changelog(releases: [Release(version: "1.11.0", build: 9, date: "2026-03-01", title: nil, notes: ["d"]),
                                        Release(version: "1.10.0", build: 8, date: "2026-02-01", title: "Big (edited)", notes: ["c"])])
check(sample.merged(with: remoteSample).releases.map(\.version) == ["1.11.0", "1.10.0", "1.2.0", "1.0.0"]
      && sample.merged(with: remoteSample).releases[1].title == "Big (edited)", "merge prefers fetched notes")
check(sample.releases[1].displayDate.hasSuffix("2, 2026"), "display date → \(sample.releases[1].displayDate)")

// The real CHANGELOG.json must be valid and match project.yml.
if let data = FileManager.default.contents(atPath: "CHANGELOG.json"), let log = try? Changelog.decode(data),
   let yml = try? String(contentsOfFile: "project.yml", encoding: .utf8) {
    func setting(_ key: String) -> String? {
        yml.split(separator: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix(key + ":") }
            .map { $0.split(separator: ":", maxSplits: 1)[1].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
    }
    let latest = log.latest!
    check(setting("MARKETING_VERSION") == latest.version, "project.yml MARKETING_VERSION (\(setting("MARKETING_VERSION") ?? "?")) == newest changelog version (\(latest.version))")
    check(setting("CURRENT_PROJECT_VERSION") == latest.build.map(String.init), "project.yml build (\(setting("CURRENT_PROJECT_VERSION") ?? "?")) == newest changelog build")
    let versions = log.releases.compactMap(\.appVersion)
    check(versions.count == log.releases.count && Set(versions).count == versions.count, "changelog versions valid and unique")
    let builds = log.releases.compactMap(\.build)
    check(builds.count == log.releases.count && builds == builds.sorted(by: >) && Set(builds).count == builds.count, "build numbers present and increasing")
    check(log.releases.allSatisfy { !$0.notes.isEmpty && $0.date.split(separator: "-").count == 3 }, "every release has notes and a YYYY-MM-DD date")
} else {
    check(false, "CHANGELOG.json and project.yml readable and valid")
}

// Saved data from older versions still loads.
let oldTodoJSON = #"[{"id":"7D5C2B1A-1111-4222-8333-944455556666","title":"Old","isDone":false,"createdAt":700000000}]"#
let decodedOld = try? JSONDecoder().decode([TodoItem].self, from: Data(oldTodoJSON.utf8))
check(decodedOld?.first?.title == "Old" && decodedOld?.first?.details == "", "to-do without details decodes")
var withDetails = TodoItem(title: "T", details: "Aisle 4"); withDetails.setDone(true)
check((try? JSONDecoder().decode(TodoItem.self, from: JSONEncoder().encode(withDetails))) == withDetails, "to-do round trip with details")
let note = Note(title: "Packing", body: "Socks\nCharger")
check(note.copyText == "Packing\n\nSocks\nCharger" && note.displayTitle == "Packing" && note.preview == "Socks Charger", "note copy/title/preview")
let untitled = Note(body: "Groceries\nMilk\nEggs")
check(untitled.displayTitle == "Groceries" && untitled.preview == "Milk Eggs" && untitled.copyText == "Groceries\nMilk\nEggs", "untitled note uses first line")
check(Note().isEmpty && Note().displayTitle == "New Note", "empty note")
check((try? JSONDecoder().decode(Note.self, from: Data(#"{"title":"x"}"#.utf8)))?.title == "x", "note decodes with missing fields")

// Up Next widget ranking.
let unNow = d(2026, 11, 12, 6, 30)   // Thursday 6:30 AM
let wakeAlarm = AlarmItem(hour: 7, minute: 0, label: "Wake", weekdays: Weekday.workdays)      // in 30 min
let evening = AlarmItem(hour: 21, minute: 0, label: "Wind down", weekdays: Set(Weekday.allCases))
let overdueTodo = TodoItem(title: "Pay bill", due: d(2026, 11, 12, 6, 0))
let soonTodo = TodoItem(title: "Leave for train", due: d(2026, 11, 12, 8, 0))
let laterTodo = TodoItem(title: "Dentist", due: d(2026, 11, 14, 9, 0))
let somedayTodo = TodoItem(title: "Read book")
func kinds(_ items: [UpNextItem]) -> [String] {
    items.map {
        switch $0.kind {
        case .alarmSoon(let a, _): "soon:\(a.label)"
        case .todo(let t): "todo:\(t.title)"
        case .nextAlarm(let a, _): "next:\(a.label)"
        }
    }
}
let upNext = UpNext.items(alarms: [evening, wakeAlarm], todos: [somedayTodo, laterTodo, soonTodo, overdueTodo], now: unNow)
// To-dos come in the To-Do tab's order: no deadline first (your order), then deadlines, soonest first.
// Timers never show (they have their own countdown on the lock screen).
check(kinds(upNext) == ["soon:Wake", "todo:Read book", "todo:Pay bill", "todo:Leave for train", "todo:Dentist"],
      "up next order → \(kinds(upNext))")
let arranged = [TodoItem(title: "B", sortIndex: 1), TodoItem(title: "A", sortIndex: 0), TodoItem(title: "Due", due: d(2026, 11, 12, 9, 0))]
check(todoTitlesInOrder(UpNext.items(alarms: [], todos: arranged, now: unNow)) == ["A", "B", "Due"], "widget to-dos follow the order you arranged in the app")
var skippedWake = wakeAlarm; skippedWake.skippedOccurrence = d(2026, 11, 12, 7, 0)
check(kinds(UpNext.items(alarms: [skippedWake], todos: [], now: unNow)).isEmpty,
      "dismissed ring disappears; the following ring (Fri 7:00) is beyond the widget window")
check(kinds(UpNext.items(alarms: [wakeAlarm], todos: [], now: d(2026, 11, 12, 5, 0))) == ["soon:Wake"], "alarm 2h away → can be dismissed (within 12 h)")
check(kinds(UpNext.items(alarms: [wakeAlarm], todos: [], now: d(2026, 11, 11, 18, 0))).isEmpty, "alarm 13h away → not in the widget yet (12 h window)")
check(kinds(UpNext.items(alarms: [], todos: [], now: unNow)).isEmpty, "nothing → empty")
let changes = UpNext.changeDates(alarms: [wakeAlarm], todos: [soonTodo], now: unNow)
check(changes.contains(d(2026, 11, 12, 7, 0)) && changes.contains(d(2026, 11, 12, 8, 0))
      && changes.contains(d(2026, 11, 12, 19, 0)), "widget refreshes at the alarm, the deadline, and 12 h before the next ring")
check(changes == changes.sorted() && changes.allSatisfy { $0 > unNow }, "change dates sorted and in the future")

// Time-of-day deadline options.
let tuesdayNoonish = d(2026, 11, 17, 12, 30)
check(QuickTime(hour: 18).apply(to: d(2026, 11, 20, 9, 0), now: tuesdayNoonish) == d(2026, 11, 20, 18, 0), "quick time keeps the chosen day")
check(QuickTime(hour: 15).apply(to: tuesdayNoonish, now: tuesdayNoonish) == d(2026, 11, 17, 15, 0), "afternoon later today")
check(QuickTime(hour: 9).apply(to: tuesdayNoonish, now: tuesdayNoonish) == d(2026, 11, 18, 9, 0), "morning already passed today → tomorrow")
check(QuickTime(hour: 21, minute: 30).apply(to: tuesdayNoonish, now: tuesdayNoonish) == d(2026, 11, 17, 21, 30), "quick times keep their minutes")
let quick = [QuickTime(hour: 9), QuickTime(hour: 21)]
check(QuickTime.matching(d(2026, 11, 17, 21, 0), in: quick) == QuickTime(hour: 21) && QuickTime.matching(d(2026, 11, 17, 21, 5), in: quick) == nil, "matching highlights exact times only")
check(AppSettings.parseQuickTimes(nil) == [480, 840, 1260], "default quick times are 8 AM, 2 PM, 9 PM")
check(AppSettings.parseQuickTimes("1260, 540,540,abc,9999") == [480, 540, 1260], "always three quick times, sorted, unique and valid")
check(AppSettings.parseQuickTimes("60,120,180,240") == [60, 120, 180], "never more than three quick times")
check(QuickTime(hour: 21).label == "9 PM" && QuickTime(hour: 9, minute: 30).label == "9:30 AM", "quick time labels are just the time")
check(AlarmSound(name: "chime") == .chime && AlarmSound(name: "Default") == .default && AlarmSound(name: "kazoo") == nil, "alarm sounds by name")
check(AlarmSound.chime.fileName == "alarmie-chime.wav" && AlarmSound.default.fileName == nil, "bundled alarm sound files")

// Deep links (widget taps).
let someID = UUID()
for link in [DeepLink.alarms, .alarm(someID), .timers, .todos, .todo(someID), .notes, .note(someID), .newNote, .newTimer, .calculator] {
    check(DeepLink(url: link.url) == link, "deep link round trip \(link.url.absoluteString)")
}
check(DeepLink(url: URL(string: "https://example.com/alarm")!) == nil && DeepLink(url: URL(string: "alarmapp://bogus")!) == nil, "foreign/unknown links ignored")
check(UpNextItem(kind: .todo(TodoItem(id: someID, title: "x"))).deepLink == .todos, "widget to-do row opens the To-Do tab")
check(UpNextItem(kind: .nextAlarm(AlarmItem(id: someID, hour: 7, minute: 0), Date())).deepLink == .alarms, "widget alarm row opens the Alarms tab")

// Editing an alarm after it rang/was dismissed makes it a new system alarm.
var rang = AlarmItem(hour: 7, minute: 0, weekdays: Weekday.workdays)
let rangPlanIDs = Set(AlarmPlan.make(for: [rang], now: now).keys)
rang.revision += 1
check(Set(AlarmPlan.make(for: [rang], now: now).keys).isDisjoint(with: rangPlanIDs), "new revision → new AlarmKit IDs even at the same time")
let legacyAlarmJSON = #"{"id":"7D5C2B1A-1111-4222-8333-944455556666","hour":6,"minute":30,"label":"","weekdays":[2,3],"isEnabled":true}"#
let legacyAlarm = try? JSONDecoder().decode(AlarmItem.self, from: Data(legacyAlarmJSON.utf8))
check(legacyAlarm?.revision == 0 && legacyAlarm?.weekdays == [.monday, .tuesday], "alarms saved before revisions still load")
check(AlarmItem.headsUpInterval == 3600, "heads-up defaults to 1 hour")
check(AppSettings.leadTimeName(15) == "15 min" && AppSettings.leadTimeName(60) == "1 hour" && AppSettings.leadTimeName(120) == "2 hours" && AppSettings.leadTimeName(1440) == "1 day", "lead time names")

// Note sorting.
let t0 = d(2026, 11, 1, 9, 0)
let nA = Note(title: "Banana", createdAt: t0, updatedAt: t0.addingTimeInterval(300), sortIndex: 2)
let nB = Note(title: "apple", createdAt: t0.addingTimeInterval(100), updatedAt: t0.addingTimeInterval(100), sortIndex: 0)
let nC = Note(title: "Cherry", createdAt: t0.addingTimeInterval(200), updatedAt: t0.addingTimeInterval(200), isPinned: true, sortIndex: 5)
func titles(_ notes: [Note]) -> [String] { notes.map(\.title) }
check(titles(NotesSort.edited.sorted([nA, nB, nC])) == ["Cherry", "Banana", "apple"], "edited, pinned first")
check(titles(NotesSort.created.sorted([nA, nB, nC])) == ["Cherry", "apple", "Banana"], "created")
check(titles(NotesSort.title.sorted([nA, nB, nC])) == ["Cherry", "apple", "Banana"], "title, case-insensitive")
check(NotesSort(rawValue: "manual") == nil, "the old Manual sort is gone (falls back to Date Edited)")
let legacyNote = try? JSONDecoder().decode(Note.self, from: Data(#"{"title":"old","createdAt":700000000}"#.utf8))
check(legacyNote?.isPinned == false && legacyNote?.title == "old", "old notes still load, unpinned")

// Recent timers.
var recents: [RecentTimer] = []
recents = RecentTimer.adding(RecentTimer(duration: 300, label: ""), to: recents)
recents = RecentTimer.adding(RecentTimer(duration: 540, label: "Pasta"), to: recents)
recents = RecentTimer.adding(RecentTimer(duration: 300, label: ""), to: recents)
check(recents.map(\.title) == ["5 minutes", "Pasta"], "recents newest first, no duplicates → \(recents.map(\.title))")
for i in 1...20 { recents = RecentTimer.adding(RecentTimer(duration: TimeInterval(i * 60), label: "T\(i)"), to: recents) }
check(recents.count == 12 && recents.first?.label == "T20", "recents capped at 12")

// App Store update lookup.
let lookupJSON = #"{"resultCount":1,"results":[{"version":"2.1.0","releaseNotes":"• Faster alarms\n• New widget\n\n- Bug fixes","trackViewUrl":"https://apps.apple.com/us/app/alarm/id123","currentVersionReleaseDate":"2026-12-01T08:00:00Z"}]}"#
let found = try? AppStoreLookup.parse(Data(lookupJSON.utf8))
check(found?.release.version == "2.1.0" && found?.release.notes == ["Faster alarms", "New widget", "Bug fixes"], "App Store notes parsed into bullets → \(found?.release.notes ?? [])")
check(found?.release.date == "2026-12-01" && found?.storeURL?.absoluteString == "https://apps.apple.com/us/app/alarm/id123", "release date and store link")
do {
    let notListed = try AppStoreLookup.parse(Data(#"{"resultCount":0,"results":[]}"#.utf8))
    check(notListed == nil, "not on the App Store → nil (no prompt)")
} catch { check(false, "not on the App Store → nil (no prompt)") }
let lookupURL = AppStoreLookup.url(bundleID: "com.example.alarm", countryCode: "US")?.absoluteString ?? ""
check(lookupURL.hasPrefix("https://itunes.apple.com/lookup?bundleId=com.example.alarm&country=us"), "lookup URL → \(lookupURL)")

// Up Next: widget settings and the just-completed check.
let withDue = TodoItem(title: "Has deadline", due: d(2026, 11, 12, 8, 0)), noDue = TodoItem(title: "No deadline")
func todoTitles(_ items: [UpNextItem]) -> [String] { items.compactMap { if case .todo(let t) = $0.kind { return t.title } else { return nil } } }
check(todoTitles(UpNext.items(alarms: [], todos: [withDue, noDue], now: unNow, options: .init(todosWithoutDeadline: false))) == ["Has deadline"], "hide to-dos without a deadline")
check(todoTitles(UpNext.items(alarms: [], todos: [withDue, noDue], now: unNow, options: .init(todosWithDeadline: false))) == ["No deadline"], "hide to-dos with a deadline")
check(UpNext.items(alarms: [wakeAlarm], todos: [], now: unNow, options: .init(alarms: false)).isEmpty, "hide alarms")
var checkedOff = withDue; checkedOff.setDone(true, at: unNow)
let lingering = UpNext.items(alarms: [], todos: [checkedOff, noDue], now: unNow.addingTimeInterval(0.5))
check(todoTitles(lingering) == ["No deadline", "Has deadline"], "just-completed to-do stays in its place for a moment")
if case .todo(let t)? = lingering.last?.kind { check(t.isDone, "…shown as done (checkmark)") } else { check(false, "…shown as done (checkmark)") }
check(todoTitles(UpNext.items(alarms: [], todos: [checkedOff, noDue], now: unNow.addingTimeInterval(3))) == ["No deadline"], "then it leaves")
check(UpNext.changeDates(alarms: [], todos: [checkedOff], now: unNow).contains(unNow.addingTimeInterval(UpNext.completedLinger)), "widget refreshes when the check is done showing")

// Note checklists.
let list = "Groceries\n☐ milk\n☑ eggs"
check(NoteChecklist.toggleItem(in: list, at: 11) == "Groceries\n☑ milk\n☑ eggs", "tapping an item checks it")
check(NoteChecklist.toggleItem(in: list, at: 18) == "Groceries\n☐ milk\n☐ eggs", "tapping a done item unchecks it")
check(NoteChecklist.toggleItem(in: list, at: 2) == nil, "plain lines aren't items")
check(NoteChecklist.firstLineCaret(in: "") == 0, "Return in the title: empty note starts at 0")
check(NoteChecklist.firstLineCaret(in: "Hello\nworld") == 0, "Return in the title: plain first line starts at 0")
check(NoteChecklist.firstLineCaret(in: "☐ milk\n☐ eggs") == 2, "Return in the title: after the first item's box")
check(NoteChecklist.firstLineCaret(in: "• one") == 2, "Return in the title: after the first bullet")
let made = NoteChecklist.toggleChecklist(in: "a\nb", selection: NSRange(location: 0, length: 3))
check(made.text == "☐ a\n☐ b" && made.selection.location == 7, "checklist button turns lines into items")
check(NoteChecklist.toggleChecklist(in: "☐ a\n☑ b", selection: NSRange(location: 0, length: 7)).text == "a\nb", "and back into plain text")
check(NoteChecklist.toggleChecklist(in: "", selection: NSRange(location: 0, length: 0)).text == "☐ ", "checklist button on an empty note")
let afterReturn = NoteChecklist.handleReturn(in: "☐ milk", at: 6)
check(afterReturn?.text == "☐ milk\n☐ " && afterReturn?.caret == 9, "Return on an item starts the next one")
check(NoteChecklist.handleReturn(in: "☐ milk\n☐ ", at: 9)?.text == "☐ milk\n", "Return on an empty item ends the checklist")
check(NoteChecklist.handleReturn(in: "plain", at: 5) == nil, "Return on plain text is a normal line break")
check(NoteChecklist.appending("bread", to: "☐ milk") == "☐ milk\n☐ bread", "adding to a checklist note adds an item")
check(NoteChecklist.appending("- bread", to: "☐ milk") == "☐ milk\n☐ bread", "list dashes become items")
check(NoteChecklist.appending("bread", to: "Shopping") == "Shopping\nbread", "adding to plain text stays plain")
check(NoteChecklist.progress(of: list).map { "\($0.done)/\($0.total)" } == "1/2", "checklist progress")
check(NoteChecklist.lines(in: list).map(\.kind) == [.plain, .unchecked, .checked], "line kinds for styling")

// Recent times in the New Timer sheet.
let usedTimers = [RecentTimer(duration: 540, label: "Pasta"), RecentTimer(duration: 300, label: "Tea"), RecentTimer(duration: 540, label: "Eggs"), RecentTimer(duration: 1800, label: "")]
check(RecentTimer.latestTimes(from: usedTimers).map(\.duration) == [540, 300, 1800], "latest three different times")
check(RecentTimer.latestTimes(from: usedTimers).first?.label == "Pasta", "with the label used last")
check(RecentTimer.latestTimes(from: [RecentTimer(duration: 600, label: "")]).map(\.duration) == [600, 300, 900], "filled in with defaults")

// Bulleted lists in notes.
check(NoteChecklist.toggleBullets(in: "a\nb", selection: NSRange(location: 0, length: 3)).text == "• a\n• b", "bullet button makes filled bullets")
check(NoteChecklist.toggleBullets(in: "• a", selection: NSRange(location: 0, length: 0)).text == "a", "and back")
check(NoteChecklist.toggleChecklist(in: "• a", selection: NSRange(location: 0, length: 0)).text == "☐ a", "a bullet becomes a checklist item")
check(NoteChecklist.handleReturn(in: "• a", at: 3)?.text == "• a\n• ", "Return continues bullets")
check(NoteChecklist.toggleItem(in: "• a", at: 0) == nil, "bullets aren't checkboxes")
check(NoteChecklist.autoBullet(in: "x\n-", at: 3, typing: " ")?.text == "x\n• ", "typing - and space makes a bullet")
check(NoteChecklist.autoBullet(in: "a-", at: 2, typing: " ") == nil, "only at the start of a line")
check(NoteChecklist.appending("bread", to: "• milk") == "• milk\n• bread", "adding to a bulleted note adds a bullet")
check(NoteChecklist.progress(of: "• a\n• b") == nil, "bullets don't count as checklist progress")
// Numbered lists
let numbered = NoteChecklist.toggleList(.numbers, in: "a\nb\nc", selection: NSRange(location: 0, length: 5))
check(numbered.text == "1. a\n2. b\n3. c", "numbered list option numbers each line")
check(numbered.selection.location == 14, "cursor stays at the end of the numbered list")
check(NoteChecklist.toggleList(.numbers, in: "1. a\n2. b", selection: NSRange(location: 0, length: 9)).text == "a\nb", "and back into plain text")
check(NoteChecklist.toggleList(.numbers, in: "• a\n• b", selection: NSRange(location: 0, length: 7)).text == "1. a\n2. b", "bullets become numbers")
check(NoteChecklist.toggleList(.checklist, in: "1. a\n2. b", selection: NSRange(location: 0, length: 9)).text == "☐ a\n☐ b", "numbers become checklist items")
check(NoteChecklist.toggleList(.numbers, in: "", selection: NSRange(location: 0, length: 0)).text == "1. ", "numbered list on an empty note")
let numReturn = NoteChecklist.handleReturn(in: "1. a", at: 4)
check(numReturn?.text == "1. a\n2. " && numReturn?.caret == 8, "Return continues the numbering")
check(NoteChecklist.handleReturn(in: "1. a\n2. b\n3. c", at: 4)?.text == "1. a\n2. \n3. b\n4. c", "Return in the middle renumbers the rest")
check(NoteChecklist.handleReturn(in: "1. a\n2. ", at: 8)?.text == "1. a\n", "Return on an empty number ends the list")
check(NoteChecklist.handleReturn(in: "9. a", at: 4)?.text == "1. a\n2. ", "numbers always count from 1")
check(NoteChecklist.handleReturn(in: "1. a\n2. b", at: 1) == nil, "Return inside the number is a normal line break")
check(NoteChecklist.kind(of: "12. x") == .numbered && NoteChecklist.prefixLength(of: "12. x") == 4, "two-digit numbers")
check(NoteChecklist.kind(of: "2026. was a year") == .plain && NoteChecklist.kind(of: "1.5 cups") == .plain, "years and decimals aren't lists")
check(NoteChecklist.renumbered("1. a\n1. b\n\n5. c", caret: 9).text == "1. a\n2. b\n\n1. c", "each run counts from 1")
let tenth = NoteChecklist.handleReturn(in: (1...9).map { "\($0). x" }.joined(separator: "\n"), at: 44)
check(tenth?.text.hasSuffix("\n10. ") == true && tenth?.caret == 49, "the tenth item gets 10.")
check(NoteChecklist.appending("bread\neggs", to: "1. milk") == "1. milk\n2. bread\n3. eggs", "adding to a numbered note continues the numbers")
check(NoteChecklist.firstLineCaret(in: "1. milk") == 3, "Return in the title: after the first number")
check(NoteChecklist.toggleItem(in: "1. a", at: 0) == nil, "numbers aren't checkboxes")

// One-time alarms that delete themselves after ringing.
var onceAlarm = AlarmItem(hour: 7, minute: 0, deletesAfterRinging: true)
onceAlarm.oneTimeDate = d(2026, 11, 30, 7, 0)
check(!onceAlarm.hasRungOnce(at: d(2026, 11, 30, 6, 59)) && onceAlarm.hasRungOnce(at: d(2026, 11, 30, 7, 0)), "a one-time alarm has rung once its time comes")
check(!AlarmItem(hour: 7, minute: 0, weekdays: [.monday]).hasRungOnce(at: d(2026, 11, 30, 8, 0)), "repeating alarms never count as rung once")
if let saved = try? JSONEncoder().encode(onceAlarm), let back = try? JSONDecoder().decode(AlarmItem.self, from: saved) {
    check(back.deletesAfterRinging, "Delete After It Rings is saved")
} else { check(false, "Delete After It Rings is saved") }
check((try? JSONDecoder().decode(AlarmItem.self, from: Data(#"{"hour":7,"minute":0}"#.utf8)))?.deletesAfterRinging == false, "older alarms don't delete themselves")

// "Remind Me Tomorrow": a day after the deadline, not after the tap.
let snoozeDue = d(2026, 11, 17, 18, 0)
check(TodoItem.dayLater(than: snoozeDue, now: d(2026, 11, 17, 20, 30)) == d(2026, 11, 18, 18, 0), "Remind Me Tomorrow: same time the next day after the deadline")
check(TodoItem.dayLater(than: snoozeDue, now: d(2026, 11, 17, 17, 45)) == d(2026, 11, 18, 18, 0), "tapped on the early reminder: still a day after the deadline")
check(TodoItem.dayLater(than: snoozeDue, now: d(2026, 11, 20, 9, 0)) == d(2026, 11, 20, 18, 0), "a deadline days ago: the next day at that time that's still ahead")
check(TodoItem.dayLater(than: nil, now: d(2026, 11, 17, 9, 0)) == d(2026, 11, 18, 9, 0), "no deadline: a day from now")

// Undo and Redo in notes.
var noteHistory = NoteHistory()
let h0 = Date(timeIntervalSince1970: 0)
noteHistory.record(.init(title: "", body: ""), at: h0)
noteHistory.record(.init(title: "", body: "H"), at: h0.addingTimeInterval(0.3))   // same burst of typing
noteHistory.record(.init(title: "", body: "He"), at: h0.addingTimeInterval(0.6))
noteHistory.record(.init(title: "", body: "Hello"), at: h0.addingTimeInterval(5)) // after a pause: a new step
let current = NoteHistory.State(title: "", body: "Hello world")
let undone1 = noteHistory.undo(from: current)
check(undone1?.body == "Hello", "undo steps back to before the last burst of typing")
let undone2 = noteHistory.undo(from: undone1!)
check(undone2?.body == "" && !noteHistory.canUndo, "…and again, to the start")
check(noteHistory.redo(from: undone2!)?.body == "Hello" && noteHistory.canRedo, "redo goes forward again")
noteHistory.record(.init(title: "", body: "Hello"), at: h0.addingTimeInterval(20))
check(!noteHistory.canRedo, "typing after undo clears redo")

// Searching notes: the text around the match, highlighted; small typos when nothing matches.
let searchNotes = [
    Note(title: "Errands", body: "☐ Pick up the parcel from the post office before noon on Friday\n☐ Buy milk"),
    Note(title: "Packing list", body: "• Socks\n• Charger\n• Passport"),
    Note(title: "Ideas", body: "A café with a reading corner"),
]
let parcel = NoteSearch.search(searchNotes, query: "parcel")
check(parcel.map(\.note.title) == ["Errands"], "search finds the note with the word")
if let hit = parcel.first?.hit, let range = hit.highlight {
    check((hit.snippet as NSString).substring(with: range) == "parcel" && hit.snippet.contains("post office"), "the preview shows the match and the text around it")
} else { check(false, "the preview shows the match and the text around it") }
check(NoteSearch.search(searchNotes, query: "cafe").map(\.note.title) == ["Ideas"], "accents don't matter")
check(NoteSearch.search(searchNotes, query: "pasport").map(\.note.title) == ["Packing list"], "a small typo still finds it when nothing matches exactly")
check(NoteSearch.search(searchNotes, query: "chargr socks").map(\.note.title) == ["Packing list"], "every word may be a letter off")
check(NoteSearch.search(searchNotes, query: "xyzzy").isEmpty && NoteSearch.search(searchNotes, query: "cat").isEmpty, "unrelated words find nothing (short words must match)")
check(NoteSearch.search(searchNotes, query: "pack").first?.hit.titleHighlight == NSRange(location: 0, length: 4), "a title match is highlighted in the title")

// Pictures in notes
let picID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
let picToken = NoteImageText.token(picID)
let pasteEnd = NoteImageText.inserting(picID, into: "Hello", at: 5)
check(pasteEnd.text == "Hello\n\(picToken)\n" && pasteEnd.caret == (pasteEnd.text as NSString).length, "pasting at the end: picture on its own line, cursor below")
let pasteMid = NoteImageText.inserting(picID, into: "ab", at: 1)
check(pasteMid.text == "a\n\(picToken)\nb", "pasting mid-line splits the line around the picture")
check(NoteImageText.inserting(picID, into: "", at: 0).text == "\(picToken)\n", "pasting into an empty note")
let picNote = "a\n\(picToken)\nb"
check(NoteImageText.images(in: picNote).map(\.id) == [picID] && NoteImageText.ids(in: picNote) == [picID], "finds the picture line")
check(NoteImageText.images(in: "say [image:not-a-uuid] here").isEmpty, "only exact picture lines count")
let tokenLen = (picToken as NSString).length
let backspaceBelow = NoteImageText.expandedDeletion(NSRange(location: 2 + tokenLen, length: 1), in: picNote)
check(backspaceBelow.map { (picNote as NSString).replacingCharacters(in: $0, with: "") } == "a\nb", "backspace on the line below removes the whole picture")
check(NoteImageText.expandedDeletion(NSRange(location: 0, length: 1), in: picNote) == nil, "deleting other text is left alone")
check(NoteImageText.imageLine(containing: 5, in: picNote) != nil && NoteImageText.imageLine(containing: 2, in: picNote) == nil, "the cursor is inside a picture line")
check(NoteImageText.readable(picNote) == "a\n[Image]\nb", "previews and copying say [Image]")
check(Note(title: "", body: "\(picToken)\nhi").displayTitle == "[Image]" && Note(title: "T", body: picNote).copyText == "T\n\na\n[Image]\nb", "titles and copied text never show the file ID")

// Backspace on a list marker removes it whole (no lone box left behind).
let boxBack = NoteChecklist.backspace(in: "a\n☐ milk", range: NSRange(location: 3, length: 1))
check(boxBack?.text == "a\nmilk" && boxBack?.caret == 2, "Backspace after a checkbox removes the checkbox")
check(NoteChecklist.backspace(in: "☐ ", range: NSRange(location: 1, length: 1))?.text == "", "Backspace on an empty checklist item clears it")
check(NoteChecklist.backspace(in: "• x", range: NSRange(location: 0, length: 1))?.text == "x", "and bullets")
check(NoteChecklist.backspace(in: "1. a\n2. b", range: NSRange(location: 7, length: 1))?.text == "1. a\nb", "and numbers")
check(NoteChecklist.backspace(in: "☐ milk", range: NSRange(location: 4, length: 1)) == nil, "deleting the item's text is normal")

// Copyable sections (``` … ``` in a note)
do {
    let note = "a\n```\ncode\nmore\n```\nb"
    let secs = NoteSections.sections(in: note)
    check(secs.count == 1, "finds a copyable section")
    let sec = secs[0]
    check(NoteSections.copyText(of: sec, in: note) == "code\nmore", "copies just the section's text")
    check(NoteSections.sections(in: "```\nlone").isEmpty, "a lone ``` is just text")
    check(NoteImageText.readable(note) == "a\ncode\nmore\nb", "previews leave out the fences")

    // Making one
    let made = NoteSections.toggle(in: "hi", selection: NSRange(location: 2, length: 0))
    check(made.text == "hi\n```\n\n```" && made.caret == 7, "the section button adds an empty section below the line")
    let onEmpty = NoteSections.toggle(in: "hi\n", selection: NSRange(location: 3, length: 0))
    check(onEmpty.text == "hi\n```\n\n```" && onEmpty.caret == 7, "on an empty line it goes right there")
    let wrapped = NoteSections.toggle(in: "x\none\ntwo\ny", selection: NSRange(location: 3, length: 5))
    check(wrapped.text == "x\n```\none\ntwo\n```\ny", "selected lines go into a section")
    let unwrapped = NoteSections.toggle(in: note, selection: NSRange(location: 7, length: 0))
    check(unwrapped.text == "a\ncode\nmore\nb", "inside a section the button takes the box away, keeping the text")

    // Removing one
    check(NoteSections.removing(sec, in: note).text == "a\nb", "deleting a section leaves no blank line")
    check(NoteSections.removing(NoteSections.sections(in: "a\n```\nx\n```")[0], in: "a\n```\nx\n```").text == "a", "deleting the last section")

    // Keeping fences whole while typing
    let openBreak = NSMaxRange(sec.open)
    check(NoteSections.edit(in: note, range: NSRange(location: openBreak, length: 1), replacement: "") == .select(sec.whole),
          "Backspace at the start of a section selects it")
    check(NoteSections.edit(in: note, range: NSRange(location: NSMaxRange(sec.close), length: 1), replacement: "") == .select(sec.whole),
          "Backspace on the line after a section selects it")
    check(NoteSections.edit(in: note, range: sec.whole, replacement: "") == .replace(text: "a\nb", caret: 2),
          "Delete with the section selected removes it")
    let emptyNote = "```\n\n```"
    check(NoteSections.edit(in: emptyNote, range: NSRange(location: 3, length: 1), replacement: "") == .replace(text: "", caret: 0),
          "Backspace in an empty section removes it")
    check(NoteSections.edit(in: note, range: NSRange(location: 8, length: 1), replacement: "") == nil, "deleting inside the text is normal")
    check(NoteSections.edit(in: note, range: NSRange(location: 8, length: 0), replacement: "x") == nil, "typing inside the text is normal")
    if case .replace(let text, _) = NoteSections.edit(in: note, range: NSRange(location: sec.close.location, length: 0), replacement: "!") {
        check(text == "a\n```\ncode\nmore!\n```\nb", "typing at the closing fence goes at the end of the section")
    } else { check(false, "typing at the closing fence goes at the end of the section") }
    if case .replace(let text, _) = NoteSections.edit(in: note, range: NSRange(location: NSMaxRange(sec.close), length: 0), replacement: "z") {
        check(text == "a\n```\ncode\nmore\n```\nz\nb", "typing after the closing fence goes on a new line")
    } else { check(false, "typing after the closing fence goes on a new line") }

    // Typing /section
    let slash = NoteSections.slashCommand(in: "a\n/section", caret: 10)
    check(slash?.text == "a\n```\n\n```" && slash?.caret == 6, "/section on its own line becomes a section there, cursor inside")
    let slashAfter = NoteSections.slashCommand(in: "todo /section", caret: 13)
    check(slashAfter?.text == "todo\n```\n\n```" && slashAfter?.caret == 9, "/section after text puts a section below")
    check(NoteSections.slashCommand(in: "a/section", caret: 9) == nil && NoteSections.slashCommand(in: "/sectio", caret: 7) == nil,
          "only the whole word /section counts")
    check(NoteSections.slashCommand(in: "```\n/section\n```", caret: 12) == nil, "not inside a section")

    // Return
    let fenceReturn = NoteSections.handleReturn(in: "x\n```", at: 5)
    check(fenceReturn?.text == "x\n```\n\n```" && fenceReturn?.caret == 6, "``` then Return makes a section")
    let leave = NoteSections.handleReturn(in: "```\ncode\n\n```\nb", at: 9)
    check(leave?.text == "```\ncode\n```\n\nb" && leave?.caret == 13, "Return on an empty last line leaves the section")
    check(NoteSections.handleReturn(in: note, at: 11) == nil, "Return in a section's text is normal")

    // The cursor skips the hidden fences
    check(NoteSections.caret(sec.open.location + 1, previous: 1, in: note)?.caret == sec.content.location, "moving down into a section")
    check(NoteSections.caret(sec.open.location + 1, previous: 8, in: note)?.caret == 1, "moving up out of a section")
    check(NoteSections.caret(sec.close.location + 1, previous: 14, in: note)?.caret == NSMaxRange(sec.close) + 1, "moving down past a section")
    check(NoteSections.caret(sec.close.location + 1, previous: 22, in: note)?.caret == sec.close.location - 1, "moving up into a section")
    check(NoteSections.caret(9, previous: 3, in: "```\nx\n```").map { $0.needsLine } == true, "a section at the end gets a line below")
    check(NoteSections.caret(8, previous: 7, in: note) == nil, "the cursor in the text stays put")
}

// Recently Deleted (notes)
let trashNow = Date(timeIntervalSince1970: 1_800_000_000)
var oldDeleted = Note(title: "Old"); oldDeleted.deletedAt = trashNow.addingTimeInterval(-31 * 86400)
var newDeleted = Note(title: "New"); newDeleted.deletedAt = trashNow.addingTimeInterval(-2 * 86400 - 60)
let keptNote = Note(title: "Kept")
check(NotesTrash.purged([oldDeleted, newDeleted, keptNote], now: trashNow).map(\.title) == ["New", "Kept"], "deleted notes are removed after 30 days")
check(NotesTrash.daysLeft(newDeleted, now: trashNow) == 28, "a note deleted 2 days ago has 28 days left")
check(newDeleted.isDeleted && !keptNote.isDeleted, "isDeleted")
if let data = try? JSONEncoder().encode([newDeleted]), let back = try? JSONDecoder().decode([Note].self, from: data) {
    check(back.first?.deletedAt == newDeleted.deletedAt, "deletedAt is saved")
} else { check(false, "deletedAt is saved") }

// Backups: nothing is lost to a bad update or a copy without the App Group.
let backupDir = FileManager.default.temporaryDirectory.appendingPathComponent("alarmie-backup-\(UUID().uuidString)")
let goodSuite = "alarmie.test.good.\(UUID().uuidString)", freshSuite = "alarmie.test.fresh.\(UUID().uuidString)"
let good = UserDefaults(suiteName: goodSuite)!, fresh = UserDefaults(suiteName: freshSuite)!
good.set(try! JSONEncoder().encode([AlarmItem(hour: 7, minute: 0)]), forKey: "alarms.v1")
good.set(try! JSONEncoder().encode([TodoItem(title: "a"), TodoItem(title: "b")]), forKey: "todos.v1")
good.set(try! JSONEncoder().encode([Note(title: "n"), oldDeleted]), forKey: "notes.v1")
good.set(true, forKey: "settings.widget.alarms")
good.set("not ours", forKey: "someone.else")
let snapshot = DataBackup.values(in: good)
check(snapshot["alarms.v1"] != nil && snapshot["settings.widget.alarms"] != nil && snapshot["someone.else"] == nil, "a backup holds Skip Alarm's data and settings only")
check(DataBackup.summary(of: snapshot).text == "1 alarm · 2 to-dos · 1 note", "backup summary counts (deleted notes left out)")
DataBackup.save(snapshot, in: backupDir, now: Date())
let foundBackups = DataBackup.backups(in: [backupDir])
check(foundBackups.count == 1 && foundBackups.first?.summary.todos == 2, "today's backup is written and read back")
check(DataBackup.restoreIfUntouched(fresh, directories: [backupDir]), "an empty, never-used storage gets the backup back at launch")
check(TodoStorageProbe.count(fresh) == 2 && fresh.bool(forKey: "settings.widget.alarms"), "restored to-dos and settings")
check(!DataBackup.restoreIfUntouched(fresh, directories: [backupDir]), "only once: after that the storage is marked as used")
check(!DataBackup.restoreIfUntouched(good, directories: [backupDir]), "storage that already has data is never overwritten")
DataBackup.save([:], in: backupDir, now: Date())
let kept = ((try? FileManager.default.contentsOfDirectory(atPath: backupDir.path)) ?? []).filter { $0.hasPrefix("before-empty-") }
check(kept.count == 1, "emptying everything keeps the previous backup aside")
check(DataBackup.dayFileName(d(2026, 11, 5, 9, 0)) == "backup-2026-11-05.plist", "one backup file per day")
let staleBackup = backupDir.appendingPathComponent("backup-2026-01-01.plist")
try? DataBackup.write(snapshot, to: staleBackup)
try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-15 * 86400)], ofItemAtPath: staleBackup.path)
DataBackup.prune(backupDir, now: Date())
check(!FileManager.default.fileExists(atPath: staleBackup.path), "backups older than 14 days are removed")
check(!DataBackup.backups(in: [backupDir]).isEmpty, "recent backups stay")
good.removePersistentDomain(forName: goodSuite); fresh.removePersistentDomain(forName: freshSuite)
try? FileManager.default.removeItem(at: backupDir)

// Up Next widget layout: the next alarm on top when it rings within 24 hours.
let layoutNow = d(2026, 11, 17, 20, 0)
let morning = AlarmItem(hour: 7, minute: 0, weekdays: Set(Weekday.allCases))
let layoutTodo = TodoItem(title: "Pay rent")
let withAlarm = UpNext.layout([UpNextItem(kind: .todo(layoutTodo)), UpNextItem(kind: .nextAlarm(morning, d(2026, 11, 18, 7, 0)))], now: layoutNow)
check(withAlarm.alarm?.alarm.id == morning.id && withAlarm.rows.count == 1, "alarm within 24 h goes on top, the rest below")
let farAlarm = UpNext.layout([UpNextItem(kind: .nextAlarm(morning, d(2026, 11, 25, 7, 0)))], now: layoutNow)
check(farAlarm.alarm != nil && farAlarm.rows.isEmpty, "the next alarm is on top even when it's days away")
let weekly = AlarmItem(hour: 9, minute: 0, weekdays: [.saturday])
check(UpNext.items(alarms: [weekly], todos: [], now: layoutNow).isEmpty, "an alarm days away isn't in the widget")

// Timer quick times.
check(AppSettings.parseTimerQuickTimes(nil) == [300, 600, 900], "default timer quick times are 5, 10 and 15 min")
check(AppSettings.parseTimerQuickTimes("120,abc") == [120, 600, 900], "always three timer quick times")
check(RecentTimer.newTimerChoices(recents: usedTimers, quickTimes: [60, 120, 180], useRecent: false).map(\.duration) == [60, 120, 180], "New Timer shows the quick times")
check(RecentTimer.newTimerChoices(recents: usedTimers, quickTimes: [60, 120, 180], useRecent: true).map(\.duration) == [540, 300, 1800], "or the recent times when that's on")

// Widget countdown: two units at most.
check(TimeFormat.countdown(from: d(2026, 11, 17, 6, 0), to: d(2026, 11, 18, 11, 37)) == "1d 5h", "days away → days and hours, no minutes")
check(TimeFormat.countdown(from: d(2026, 11, 17, 6, 0), to: d(2026, 11, 17, 8, 4)) == "2h 4m", "hours away → hours and minutes")

// To-do order on the To-Do tab.
let oNow = d(2026, 11, 17, 9, 0)
let tA = TodoItem(title: "A", due: d(2026, 11, 17, 10, 0), sortIndex: 0)
let tB = TodoItem(title: "B", due: d(2026, 11, 17, 18, 0), sortIndex: 1)
let tC = TodoItem(title: "C", sortIndex: 2)
check([tC, tA, tB].inListOrder.map(\.title) == ["A", "B", "C"], "list order follows the arranged places")
check([tA, tB, tC].moving(from: IndexSet(integer: 2), to: 0).map(\.title) == ["C", "A", "B"], "dragging the last to-do to the top")
check([tA, tB, tC].moving(from: IndexSet(integer: 0), to: 3).map(\.title) == ["B", "C", "A"], "dragging the first to-do to the bottom")
let noon = TodoItem(title: "Noon", due: d(2026, 11, 17, 12, 0))
let placedNoon = [tA, tB, tC].sortIndex(forNew: noon)
check(placedNoon > 0 && placedNoon < 1, "a new to-do slots in by deadline (between A and B)")
check([tA, tB, tC].sortIndex(forNew: TodoItem(title: "Later")) > 2, "a new to-do without a deadline goes last")
let legacy = [TodoItem(title: "Late", due: d(2026, 11, 18, 9, 0)), TodoItem(title: "Soon", due: d(2026, 11, 17, 11, 0))]
check(legacy.inListOrder.map(\.title) == ["Soon", "Late"], "to-dos from before reordering keep deadline order")
_ = oNow
let doneD = { var t = TodoItem(title: "Done", due: d(2026, 11, 17, 8, 0)); t.isDone = true; return t }()
let sections = [tB, tC, TodoItem(title: "D", sortIndex: 0.5), tA, doneD].tabSections
check(sections.todos.map(\.title) == ["D", "C"], "To-Do tab: to-dos without a deadline first, in your order")
check(sections.deadlines.map(\.title) == ["A", "B"], "To-Do tab: to-dos with a deadline below, soonest first; done ones left out")

// Stopwatch.
let sw0 = d(2026, 11, 17, 9, 0)
var sw = Stopwatch()
check(sw.isReset && sw.elapsed(at: sw0) == 0, "a new stopwatch is at zero")
sw.start(at: sw0)
check(sw.elapsed(at: sw0.addingTimeInterval(65)) == 65, "it counts while running (even with the app closed)")
sw.lap(at: sw0.addingTimeInterval(30))
sw.pause(at: sw0.addingTimeInterval(65))
check(sw.elapsed(at: sw0.addingTimeInterval(500)) == 65, "paused, it holds its time")
sw.start(at: sw0.addingTimeInterval(600))
sw.lap(at: sw0.addingTimeInterval(610))
check(sw.lapSplits().map(\.split) == [45, 30] && sw.lapSplits().first?.number == 2, "laps: newest first, each its own length")
check(Stopwatch.format(65.07) == "1:05.07" && Stopwatch.format(3723.5) == "1:02:03.50", "stopwatch formatting")
sw.reset()
check(sw.isReset, "reset clears it")

// Links.
check(LinkText.linkify("see https://example.com/a?b=1 now") == "see [link](https://example.com/a?b=1) now", "a pasted web address becomes a link")
check(LinkText.linkify("Go to example.com.") == "Go to [link](example.com).", "bare domains, without the full stop")
check(LinkText.linkify("www.apple.com, then") == "[link](www.apple.com), then", "www. addresses, without the comma")
check(LinkText.linkify("(see https://en.wikipedia.org/wiki/Swift_(programming_language))") == "(see [link](https://en.wikipedia.org/wiki/Swift_(programming_language)))", "brackets inside an address stay; the closing one outside goes")
check(LinkText.linkify("mail me at nick@gmail.com or 3.14 e.g. node.js") == "mail me at nick@gmail.com or 3.14 e.g. node.js", "emails, numbers and file names are left alone")
check(LinkText.linkify("[link](https://a.com) and b.io") == "[link](https://a.com) and [link](b.io)", "existing links aren't linked twice")
check(LinkText.linkify("call localhost:3000 now", alsoLinking: ["localhost:3000"]) == "call [link](localhost:3000) now", "links made by hand are kept when a to-do is saved")
let wiki = "a [link](https://en.wikipedia.org/wiki/A_(b)) z"
check(LinkText.links(in: wiki).first?.address == "https://en.wikipedia.org/wiki/A_(b)" && LinkText.links(in: wiki).first?.range == NSRange(location: 2, length: 43), "links are found with their address")
check(LinkText.display(wiki) == "a link z" && LinkText.expanded(wiki) == "a https://en.wikipedia.org/wiki/A_(b) z", "shown as \"link\", copied as the address")
check(LinkText.links(in: "[link](not closed").isEmpty && LinkText.links(in: "[link](has space)").isEmpty, "broken links are plain text")
check(LinkText.linkifyAddress(endingAt: 11, in: "example.com ")?.text == "[link](example.com) " && LinkText.linkifyAddress(endingAt: 5, in: "example.com ") == nil, "a space after a typed address makes it a link")
check(LinkText.makeLink(in: "go to my server ok", range: NSRange(location: 6, length: 10))! == ("go to [link](my%20server) ok", 25), "Make Link: the selection links to itself, spaces kept outside")
check(LinkText.makeLink(in: "[link](a.com)", range: NSRange(location: 2, length: 3)) == nil, "Make Link isn't offered on a link")
let one = "x [link](a.com) y"
check(LinkText.removeLink(LinkText.links(in: one)[0], in: one) == ("x a.com y", 7), "Remove Link leaves the address")
check(LinkText.caret(5, previous: 2, in: one) == 15 && LinkText.caret(5, previous: 16, in: one) == 2 && LinkText.caret(14, previous: nil, in: one) == 15 && LinkText.caret(2, previous: nil, in: one) == nil, "the cursor skips over a link")
check(LinkText.expandedEdit(NSRange(location: 14, length: 1), in: one) == NSRange(location: 2, length: 13), "Backspace after a link deletes it whole")
check(LinkText.expandedEdit(NSRange(location: 0, length: 1), in: one) == nil && LinkText.expandedEdit(NSRange(location: 0, length: 17), in: one) == nil, "edits beside or around a link are left alone")
check(LinkText.edit(in: one, range: NSRange(location: 14, length: 1), replacement: "")! == ("x  y", 2), "deleting into a link removes it")
check(LinkText.edit(in: "a ", range: NSRange(location: 2, length: 0), replacement: "see https://b.co/x")! == ("a see [link](https://b.co/x)", 28), "pasting an address makes a link")
check(LinkText.edit(in: one, range: NSRange(location: 6, length: 0), replacement: "z")! == ("x [link](a.com)z y", 16), "typing inside a link goes after it")
check(LinkText.edit(in: one, range: NSRange(location: 1, length: 0), replacement: "z") == nil && LinkText.edit(in: "a", range: NSRange(location: 1, length: 0), replacement: "bc") == nil, "other edits happen as usual")
check(LinkText.url(for: "example.com")?.absoluteString == "https://example.com" && LinkText.url(for: "http://a.b")?.absoluteString == "http://a.b"
      && LinkText.url(for: "localhost:3000")?.absoluteString == "https://localhost:3000" && LinkText.url(for: "me@x.com")?.absoluteString == "mailto:me@x.com", "addresses open with the right scheme")
check(Note(body: "Read [link](a.com)\nok").displayTitle == "Read link" && Note(title: "t", body: "Read [link](a.com)").copyText == "t\n\nRead a.com", "note titles show \"link\", Copy gives the address")

// Calculator.
func calc(_ keys: String) -> Calculator {
    var c = Calculator()
    for ch in keys {
        switch ch {
        case "A": c.press(.clear)
        case "S": c.press(.sign)
        case "<": c.press(.backspace)
        default: if let key = CalculatorKey(keyboard: String(ch)) { c.press(key) }
        }
    }
    return c
}
check(calc("").display == "0" && calc("").clearTitle == "AC", "calculator starts at 0")
check(calc("2+3*4=").display == "14", "× before +")
check(calc("2+3*4=").expression == "2 + 3 × 4 =", "the expression shows above the result")
check(calc("2+3*").expression == "2 + 3 ×" && calc("2+3*").display == "3", "while typing: the expression so far, and the last number")
check(calc("10-4/2=").display == "8", "÷ before −")
check(calc(".1+.2=").display == "0.3", "decimals add exactly")
check(calc("1/3=").display == "0.3333333333", "long results are rounded")
check(calc("2/3*3=").display == "2", "rounding hides tiny leftovers")
check(calc("1234567").display == "1,234,567", "thousands separators")
check(calc("5/0=").display == "Error" && calc("5/0=3").display == "3", "dividing by zero is an error until the next number")
check(calc("2+3==").display == "8" && calc("2+3==").expression == "5 + 3 =", "= again repeats the last step")
check(calc("5+*2=").display == "10", "pressing another operator replaces the last one")
check(calc("5+=").display == "10", "5 + = uses 5 again")
check(calc("2+3=4").display == "4" && calc("2+3=4").expression == "", "a digit after a result starts over")
check(calc("2+3=*2=").display == "10", "an operator after a result carries on from it")
check(calc("12S").display == "-12" && calc("S5").display == "-5", "± flips the sign")
check(calc("5+S3=").display == "2", "± after an operator types a negative number")
check(calc("50+10%=").display == "55" && calc("50%").display == "0.5" && calc("8*50%=").display == "4", "%: of the number before + or −, otherwise ÷ 100")
check(calc("123<").display == "12" && calc("7<").display == "0" && calc("2+3=<").display == "5", "backspace removes a typed digit, not a result")
check(calc("12").clearTitle == "C" && calc("12A").display == "0" && calc("12A").clearTitle == "AC", "C clears the number being typed")
check(calc("2+12A3=").display == "5", "C keeps the expression")
check(calc("2+3A").expression == "2 +" && calc("2+3AA").expression == "", "AC clears everything")
check(calc("1.2.3").display == "1.23", "only one decimal point")
check(calc("0000").display == "0" && calc(".5").display == "0.5", "leading zeros and a bare point")
check(calc("1234567890123456789").display == "123,456,789,012,345", "at most 15 digits")
check(calc("123456789*100000000=").display == "1.23457e16", "huge results in scientific notation")
check(calc("12.5").copyText == "12.5" && calc("12.").copyText == "12", "copy gives the plain number")
check(Calculator.format(Decimal(string: "-0.0000000001")!) == "-1e-10", "tiny results in scientific notation")

// MARK: - Note dictation

do {
    func dictate(_ parts: [String], into text: String, selection: NSRange?) -> String {
        var (body, range) = NoteDictation.anchor(in: text, selection: selection)
        for part in parts { (body, range) = NoteDictation.insert(part, into: body, replacing: range) }
        return body
    }
    check(dictate(["Buy", "Buy milk", "Buy milk and eggs"], into: "", selection: nil) == "Buy milk and eggs",
          "each update replaces the last one")
    check(dictate(["Call mom"], into: "Groceries", selection: nil) == "Groceries\nCall mom",
          "not typing: on a new line at the end")
    check(dictate(["Call mom"], into: "Groceries\n", selection: nil) == "Groceries\nCall mom",
          "no extra blank line when the note ends with one")
    check(dictate(["and eggs"], into: "milk", selection: NSRange(location: 4, length: 0)) == "milk and eggs",
          "a space after the word before")
    check(dictate(["very"], into: "a big dog", selection: NSRange(location: 2, length: 0)) == "a very big dog",
          "a space before the word after")
    check(dictate(["small"], into: "a big dog", selection: NSRange(location: 2, length: 3)) == "a small dog",
          "replaces the selection")
    check(dictate(["done"], into: "☐ ", selection: NSRange(location: 2, length: 0)) == "☐ done",
          "no double space after a list marker")
    check(dictate(["Well", ""], into: "x", selection: NSRange(location: 1, length: 0)) == "x",
          "an empty update takes the words back out")
    check(dictate(["it works"], into: "see.", selection: NSRange(location: 3, length: 0)) == "see it works.",
          "no space before punctuation")
}

// MARK: - Weekly reminder

do {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    func at(_ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
    }
    check(NudgePlan.dates(after: at(1, 4, 9), count: 3, calendar: calendar) == [at(1, 11, 19), at(1, 18, 19), at(1, 25, 19)],
          "7 PM a week after opening, then weekly")
    check(NudgePlan.dates(after: at(1, 4, 22), count: 1, calendar: calendar) == [at(1, 12, 19)],
          "never before a full week has passed")
    check(NudgePlan.dates(after: at(3, 4, 9), count: 2, calendar: calendar) == [at(3, 11, 19), at(3, 18, 19)],
          "still 7 PM after the clocks change")
}

// MARK: - Usage counts

do {
    let names = AnalyticsEvent.allCases.map(\.rawValue)
    check(Set(names).count == names.count, "every button has its own name")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let old = AnalyticsTap(.alarmNew, time: start.addingTimeInterval(-5 * 86_400), id: "old")
    let fresh = AnalyticsTap(.timerNew, time: start, id: "fresh")
    check(AnalyticsPayload.stillUseful([old, fresh], now: start) == [fresh], "taps too old for Mixpanel are dropped")
    let many = (0..<1_200).map { AnalyticsTap(.alarmNew, time: start, id: "\($0)") }
    check(AnalyticsPayload.stillUseful(many, now: start).first?.id == "200", "only the newest taps wait")
    let body = try AnalyticsPayload.body([fresh], token: "t", installID: "i", version: "1.0", device: "iPhone")
    let sent = try JSONSerialization.jsonObject(with: body) as? [[String: Any]]
    let properties = sent?.first?["properties"] as? [String: Any]
    check(sent?.first?["event"] as? String == AnalyticsEvent.timerNew.rawValue, "sends the button's name")
    check(Set(properties.map { Array($0.keys) } ?? []) == ["token", "time", "distinct_id", "$insert_id", "app_version", "device"],
          "sends nothing else about you")
    check(AnalyticsPayload.isSettled(status: 200) && AnalyticsPayload.isSettled(status: 400), "sent or refused: done")
    check(![nil, 408, 429, 503].contains { AnalyticsPayload.isSettled(status: $0) }, "try again later")
}

// MARK: - Asking for a review

do {
    let day: TimeInterval = 86_400
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func good(_ timing: inout ReviewTiming, _ moments: [ReviewTiming.Moment], at now: Date) {
        for moment in moments { timing.happened(moment, now: now) }
    }

    var new = ReviewTiming(now: start)
    good(&new, [.timer, .timer, .note], at: start)
    check(!new.isDue(now: start.addingTimeInterval(60)), "never in the first days")
    let later = start.addingTimeInterval(4 * day)
    check(!new.isDue(now: later), "a good moment from days ago doesn't count as recent")
    new.happened(.timer, now: later)
    check(!new.isDue(now: later.addingTimeInterval(29)), "not right after a timer")
    check(new.isDue(now: later.addingTimeInterval(30)), "half a minute after a timer")

    var known = ReviewTiming(now: start, returning: true)
    good(&known, [.timer, .note], at: start)
    check(!known.isDue(now: start.addingTimeInterval(60)), "two good moments aren't enough")
    known.happened(.alarm, now: start)
    check(!known.isDue(now: start.addingTimeInterval(9 * 60)), "leaves you alone after an alarm")
    known.happened(.note, now: start.addingTimeInterval(60))
    check(!known.isDue(now: start.addingTimeInterval(9 * 60)), "a note doesn't cut that short")
    check(known.isDue(now: start.addingTimeInterval(10 * 60)), "ten minutes after an alarm")

    known.asked(now: start)
    good(&known, [.note, .note, .note], at: start.addingTimeInterval(100 * day))
    check(!known.isDue(now: start.addingTimeInterval(100 * day + 60)), "not again for months")
    good(&known, [.note], at: start.addingTimeInterval(121 * day))
    check(known.isDue(now: start.addingTimeInterval(121 * day + 60)), "again after four months")
    var likes = known
    likes.likedIt()
    check(!likes.isDue(now: start.addingTimeInterval(121 * day + 60)), "never again once you like it")
    for n in 1...2 { known.asked(now: start.addingTimeInterval(Double(n) * 200 * day)) }
    good(&known, [.note, .note, .note], at: start.addingTimeInterval(900 * day))
    check(!known.isDue(now: start.addingTimeInterval(900 * day + 60)), "three times at most")
    let copy = try JSONDecoder().decode(ReviewTiming.self, from: JSONEncoder().encode(known))
    check(copy == known, "remembered between launches")
}

do {
    check(FeedbackText.clean("  too loud \n") == "too loud", "feedback is trimmed")
    check(FeedbackText.properties("Too loud") == ["message": "Too loud"], "short feedback is one value")
    let long = String(repeating: "abcde", count: 120)
    let pieces = FeedbackText.properties(long)
    check(pieces.count == 2 && pieces["message"]! + pieces["message_2"]! == long.prefix(FeedbackText.maxLength), "long feedback arrives whole")
    let emoji = FeedbackText.properties(String(repeating: "👩‍👩‍👧‍👦é", count: 40))
    check(emoji.values.allSatisfy { $0.utf8.count <= FeedbackText.pieceBytes }, "no value is longer than Mixpanel keeps")
    check((1...emoji.count).map { emoji[$0 == 1 ? "message" : "message_\($0)"]! }.joined() == String(repeating: "👩‍👩‍👧‍👦é", count: 40), "emoji aren't cut in half")

    let tap = AnalyticsTap(feedback: "Too loud", id: "f")
    let stored = try JSONDecoder().decode(AnalyticsTap.self, from: JSONEncoder().encode(tap))
    let body = try AnalyticsPayload.body([stored, AnalyticsTap(.reviewNo)], token: "t", installID: "i", version: "1.0", device: "iPhone")
    let sent = try JSONSerialization.jsonObject(with: body) as? [[String: Any]]
    check(sent?[0]["event"] as? String == "Review: Feedback Sent" && (sent?[0]["properties"] as? [String: Any])?["message"] as? String == "Too loud", "feedback is sent with its message")
    let support = try AnalyticsPayload.body([AnalyticsTap(feedback: "Help", .supportSent)], token: "t", installID: "i", version: "1.0", device: "iPhone")
    let sentSupport = try JSONSerialization.jsonObject(with: support) as? [[String: Any]]
    check(sentSupport?[0]["event"] as? String == "Support: Message Sent" && (sentSupport?[0]["properties"] as? [String: Any])?["message"] as? String == "Help", "a support message is its own event")
    check((sent?[1]["properties"] as? [String: Any])?["message"] == nil, "taps never carry a message")
    let old = try JSONDecoder().decode(AnalyticsTap.self, from: Data(#"{"name":"Tab: Notes","time":0,"id":"x"}"#.utf8))
    check(old.feedback == nil, "taps saved by earlier versions still load")
}

// MARK: - Shared notes

do {
    let id = "0123456789abcdef0123456789abcdef", key = "00ff10a0b0c0d0e0f00102030405060a"
    let link = NoteShareLink(id: id, key: key)!
    check(link.url.absoluteString == "https://alarm-five-theta.vercel.app/n/\(id)#\(key)", "a share link")
    check(NoteShareLink(url: link.url) == link, "a web link opens its note")
    check(NoteShareLink(url: URL(string: "alarmapp://shared-note/\(id)#\(key)")!) == link, "the website's button opens the same note")
    check(NoteShareLink.hex(link.keyData) == key && link.keyData.count == 16, "the key survives the link")
    let cut = URL(string: "https://alarm-five-theta.vercel.app/n/\(id)")!
    check(NoteShareLink.isShareLink(cut) && NoteShareLink(url: cut) == nil, "a link without its key is recognized but doesn't open")
    check(!NoteShareLink.isShareLink(URL(string: "https://example.com/n/\(id)#\(key)")!), "other websites aren't share links")
    check(!NoteShareLink.isShareLink(DeepLink.notes.url), "the app's own links aren't share links")

    let kept = UUID(), lost = UUID(), copy = UUID()
    let note = SharedNote(title: "Trip", body: "a\n\(NoteImageText.token(kept))\n\(NoteImageText.token(lost))\nb",
                          images: [kept.uuidString: Data([1, 2, 3])])
    check(note.body(savedImages: [kept: copy]) == "a\n\(NoteImageText.token(copy))\nb", "a copy uses its own pictures; missing ones are left out")
    let json = try! JSONEncoder().encode(note)
    check((try? JSONDecoder().decode(SharedNote.self, from: json)) == note, "a shared note survives saving")
    check(String(decoding: json, as: UTF8.self).contains("\"AQID\""), "pictures are base64, as the website reads them")
}

// Skip, then Undo.
do {
    let evening = d(2026, 10, 29, 21, 0), ring = d(2026, 10, 30, 7, 0)
    var daily = AlarmItem(hour: 7, minute: 0, weekdays: Weekday.workdays)
    daily.skip(ring)
    check(daily.isEnabled && daily.skippedRing(at: evening) == ring, "a skipped alarm stays on and says which ring")
    check(daily.nextFireDate(after: evening) == d(2026, 11, 2, 7, 0), "it rings on its next day")
    check(daily.skippedRing(at: ring) == nil, "nothing to undo once its time has come")
    daily.undoSkip(at: evening)
    check(daily.nextFireDate(after: evening) == ring && daily.skippedOccurrence == nil, "undo brings the ring back")

    var once = AlarmItem(hour: 7, minute: 0, oneTimeDate: ring, deletesAfterRinging: true)
    once.skip(ring)
    check(!once.isEnabled && once.skippedRing(at: evening) == ring, "a skipped one-time alarm is off, but can be undone")
    once.undoSkip(at: evening)
    check(once.isEnabled && once.nextFireDate(after: evening) == ring, "undo puts a one-time alarm back at its time")
    once.skip(ring); once.undoSkip(at: ring.addingTimeInterval(60))
    check(!once.isEnabled, "too late to undo")
}

// Without Extra Tabs, only links to alarms open; and the purchase is never part of a backup.
check(DeepLink.alarms.isAboutAlarms && DeepLink.alarm(UUID()).isAboutAlarms, "alarm links are free")
check(![DeepLink.timers, .newTimer, .todos, .notes, .newNote, .calculator].contains(where: \.isAboutAlarms), "the other tabs need Extra Tabs")
check(!AppSettings.hasExtraTabsKey.hasPrefix("settings."), "the purchase isn't in backups")

print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
