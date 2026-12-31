import Foundation

/// Sample alarms, timers, to-dos and notes for the App Store screenshots. Only used when the app is
/// launched with `-AlarmieScreenshots` (the screenshot workflow does that in the Simulator): it
/// replaces what's saved with the samples and never asks for permissions, so no prompt covers the
/// screen. A normal launch never touches this.
enum ScreenshotDemo {
    static var isActive: Bool { ScreenshotMode.isActive }

    /// The screen to start on: `-AlarmieScreen notes` (any alarmapp:// link without the scheme).
    /// Passed at launch because opening a link from outside shows an "Open in Skip Alarm?" prompt.
    static var startLink: URL? {
        let arguments = ProcessInfo.processInfo.arguments
        guard isActive, let index = arguments.firstIndex(of: "-AlarmieScreen"), index + 1 < arguments.count else { return nil }
        return URL(string: "\(DeepLink.scheme)://\(arguments[index + 1])")
    }

    /// The sample note the workflow opens (alarmapp://note/<id>).
    static let featuredNoteID = UUID(uuidString: "A1A1E000-0000-4000-8000-000000000001")!

    /// The Calculator screenshot shows a finished sum.
    static var calculator: Calculator {
        var calculator = Calculator()
        if isActive { "86.40÷4=".forEach { character in CalculatorKey(keyboard: String(character)).map { calculator.press($0) } } }
        return calculator
    }

    /// Puts the samples in place. Call before anything loads.
    static func installIfActive(now: Date = Date()) {
        guard isActive else { return }
        let calendar = Calendar.current
        let weekdays = Weekday.workdays
        // The alarm screenshots are taken "the evening before": Wake up is always tomorrow's only
        // morning alarm, whatever day the workflow runs, so exactly one alarm offers Skip.
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now).flatMap { Weekday(date: $0, calendar: calendar) }
        let worksTomorrow = tomorrow.map(weekdays.contains) ?? true
        var wakeUp = AlarmItem(hour: 6, minute: 45, label: "Wake up", weekdays: worksTomorrow ? weekdays : Set(Weekday.allCases))
        if ProcessInfo.processInfo.arguments.contains("-AlarmieSkipNext") {
            wakeUp.skippedOccurrence = wakeUp.nextOccurrence(after: now, calendar: calendar)
        }
        AlarmStorage.save([
            wakeUp,
            worksTomorrow ? AlarmItem(hour: 8, minute: 30, label: "Weekend run", weekdays: Weekday.weekend, sound: .rise)
                : AlarmItem(hour: 8, minute: 30, label: "School run", weekdays: weekdays, sound: .rise),
            AlarmItem(hour: 13, minute: 0, label: "Take vitamins", weekdays: weekdays, sound: .chime),
            AlarmItem(hour: 21, minute: 30, label: "Wind down", weekdays: Set(Weekday.allCases), isEnabled: false, sound: .bells),
        ])

        func timer(_ label: String, minutes: Int, left: TimeInterval) -> TimerItem {
            TimerItem(id: UUID(), label: label, duration: TimeInterval(minutes * 60), state: .running, fireDate: now.addingTimeInterval(left), remaining: left)
        }
        TimerStorage.save([
            timer("Pasta", minutes: 10, left: 6 * 60 + 42),
            timer("Laundry", minutes: 45, left: 31 * 60 + 5),
            timer("Bread in the oven", minutes: 35, left: 12 * 60 + 20),
            TimerItem(id: UUID(), label: "Focus", duration: 25 * 60, state: .paused, fireDate: now, remaining: 18 * 60),
        ])
        RecentTimerStorage.save([
            RecentTimer(duration: 10 * 60, label: "Pasta"),
            RecentTimer(duration: 25 * 60, label: "Focus"),
            RecentTimer(duration: 3 * 60, label: "Tea"),
        ])

        func at(days: Int, hour: Int, minute: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: now)) ?? now
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? now
        }
        TodoStorage.save([
            TodoItem(title: "Book flights for the trip", details: "Compare prices on [link](www.google.com/travel/flights)", sortIndex: 0),
            TodoItem(title: "Call the dentist", sortIndex: 1),
            TodoItem(title: "Water the plants", sortIndex: 2),
            TodoItem(title: "Pay electricity bill", due: at(days: 0, hour: 18)),
            TodoItem(title: "Pick up the parcel", details: "Post office closes at 5", due: at(days: 1, hour: 16, minute: 30)),
            TodoItem(title: "Team lunch", due: at(days: 3, hour: 12, minute: 30)),
            TodoItem(title: "Buy groceries", isDone: true, completedAt: now),
        ])

        NoteStorage.save([
            Note(id: featuredNoteID, title: "Weekend trip",
                 body: """
                 ☑ Book the cabin
                 ☐ Pack hiking boots
                 ☐ Download offline maps
                 ☐ Charge the camera
                 Trail info: [link](www.nps.gov)
                 ```
                 Cabin door code: 4821
                 ```
                 • Leave Friday at 4 PM
                 • Back Sunday evening
                 """,
                 createdAt: now.addingTimeInterval(-86_400 * 3), updatedAt: now.addingTimeInterval(-600), isPinned: true),
            Note(title: "Recipe ideas", body: "Lemon pasta\nThai green curry\nShakshuka for Sunday brunch",
                 createdAt: now.addingTimeInterval(-86_400 * 6), updatedAt: now.addingTimeInterval(-7_200)),
            Note(title: "Gift list", body: "• Mom: a cozy scarf\n• Sam: the new board game\n• Alex: concert tickets",
                 createdAt: now.addingTimeInterval(-86_400 * 10), updatedAt: now.addingTimeInterval(-86_400)),
            Note(title: "Books to read", body: "☐ Project Hail Mary\n☑ The Midnight Library\n☐ Atomic Habits",
                 createdAt: now.addingTimeInterval(-86_400 * 20), updatedAt: now.addingTimeInterval(-86_400 * 2)),
        ])
    }
}
