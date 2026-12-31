import Foundation
import UserNotifications

/// A weekly reminder for when you haven't opened the app in a week. It's scheduled on the device, with no
/// server: every time the app opens, the reminders waiting are pushed back a week, so they only come
/// if you stay away. Off in To-Do settings.
enum WeeklyNudge {
    static let categoryID = "WEEKLY_NUDGE"
    private static var ids: [String] { (0..<NudgePlan.weeks).map { "nudge.\($0)" } }

    /// The app was opened, or the setting changed: starts the week again.
    static func restart(now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: ids)
        guard AppSettings.weeklyNudgeEnabled, AppSettings.hasExtraTabs, // it's about to-dos and notes
              !ScreenshotMode.isActive else {
            return center.removePendingNotificationRequests(withIdentifiers: ids)
        }
        for (index, date) in NudgePlan.dates(after: now, count: NudgePlan.weeks).enumerated() {
            let message = NudgePlan.messages[index % NudgePlan.messages.count]
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default
            content.categoryIdentifier = categoryID
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            // The same identifiers every time, so these replace the ones already waiting.
            center.add(UNNotificationRequest(identifier: ids[index], content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
