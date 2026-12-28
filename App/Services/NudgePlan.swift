import Foundation

/// When the weekly reminder comes, and what it says. `WeeklyNudge` schedules it.
enum NudgePlan {
    /// One a week for this many weeks, then the app stops asking until it's opened again.
    static let weeks = 8

    static let messages: [(title: String, body: String)] = [
        ("Any new reminders to add?", "Write down what's coming up and get a notification when it's due."),
        ("Something on your mind?", "Put it in a to-do or a note before you forget."),
        ("Planning the week?", "Add your to-dos and set your alarms in a minute."),
        ("Anything you keep putting off?", "Give it a deadline and Swiss Alarm will remind you."),
    ]

    /// 7 PM on the first day that's a full week after `opened`, then the same time every week.
    static func dates(after opened: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        guard let week = calendar.date(byAdding: .day, value: 7, to: opened),
              let first = calendar.nextDate(after: week, matching: DateComponents(hour: 19, minute: 0), matchingPolicy: .nextTime) else { return [] }
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: 7 * $0, to: first) }
    }
}
