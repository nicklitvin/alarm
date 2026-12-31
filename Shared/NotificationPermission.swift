import UserNotifications

/// The one place that asks for notifications, so every way of asking does the same on "Allow".
enum NotificationPermission {
    /// Asks if the user hasn't been asked yet. Allowing turns the alarm heads-up on, even when a
    /// restored backup had it off; it can be turned off again in Alarm settings.
    static func askIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        if (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true {
            AppSettings.store.set(true, forKey: AppSettings.alarmHeadsUpEnabledKey)
        }
    }
}
