import SwiftUI
import UserNotifications

@main
struct AlarmApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // App Store screenshots only (a launch argument the Simulator workflow passes).
        ScreenshotDemo.installIfActive()
        if let link = ScreenshotDemo.startLink { AppNavigation.shared.open(url: link) }
        // Before anything loads: if the storage is brand new but a backup has data (a reinstall,
        // or a copy signed without the App Group), put the backup back.
        Backups.restoreIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(AlarmController.shared)
                .environment(TimerController.shared)
                .environment(TodoController.shared)
                .environment(NotesController.shared)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Our scene delegate sees a widget's link as the window is created, before the first frame,
    /// so the app opens straight on the right tab (instead of Alarms, then switching).
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = LaunchLinkSceneDelegate.self
        return configuration
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationScheduler.registerCategories()
        Task { await TimerNotifications.removeLegacyWarnings() }
        BackgroundRefresh.register()
        Analytics.start()
        ReviewPrompt.shared.start()
        if !ScreenshotMode.isActive { Purchases.shared.start() }
        _ = TimerController.shared
        _ = AlarmController.shared
        _ = TodoController.shared

        // The widget's Dismiss button reaches the alarms through this.
        AlarmIntentBridge.dismiss = { id in
            Analytics.tap(.widgetDismissAlarm)
            await AlarmController.shared.dismissNextRing(of: id)
        }
        // The Mac app's menu bar item (does nothing on iPhone and iPad).
        MenuBarBridge.install()
        return true
    }

    /// Show the heads-up banner even while the app is open.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Handles notification taps and actions. Action buttons run with the app in the background.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let content = response.notification.request.content
        let userInfo = content.userInfo

        switch response.actionIdentifier {
        case NotificationScheduler.dismissActionID:
            guard let id = (userInfo[NotificationScheduler.alarmIDKey] as? String).flatMap(UUID.init(uuidString:)) else { return }
            Analytics.tap(.notificationDismissAlarm)
            await AlarmController.shared.dismissNextRing(of: id, referenceDate: response.notification.date)

        case TodoReminders.doneActionID:
            guard let id = (userInfo[TodoReminders.todoIDKey] as? String).flatMap(UUID.init(uuidString:)) else { return }
            Analytics.tap(.notificationTodoDone)
            await TodoController.shared.setDone(true, for: id)

        case TodoReminders.snoozeActionID:
            guard let id = (userInfo[TodoReminders.todoIDKey] as? String).flatMap(UUID.init(uuidString:)) else { return }
            Analytics.tap(.notificationTodoLater)
            await TodoController.shared.snooze(id)

        case TodoReminders.snoozeDayActionID:
            guard let id = (userInfo[TodoReminders.todoIDKey] as? String).flatMap(UUID.init(uuidString:)) else { return }
            Analytics.tap(.notificationTodoTomorrow)
            await TodoController.shared.snoozeToNextDay(id)

        case let action where TimerExtendActions.minutesByAction[action] != nil:
            guard let id = (userInfo[TimerExtendActions.timerIDKey] as? String).flatMap(UUID.init(uuidString:)),
                  let minutes = TimerExtendActions.minutesByAction[action] else { return }
            Analytics.tap(.notificationExtendTimer)
            await TimerController.shared.extend(id, by: TimeInterval(minutes * 60))

        case UNNotificationDefaultActionIdentifier:
            Analytics.tap(.notificationOpen)
            // Tapping opens the app: the alarm heads-up opens the Alarms tab, where the Dismiss
            // card is already showing; a to-do's opens that to-do, and the weekly reminder the To-Do tab.
            let todoID = (userInfo[TodoReminders.todoIDKey] as? String).flatMap(UUID.init(uuidString:))
            await MainActor.run {
                if content.categoryIdentifier == TodoReminders.categoryID {
                    AppNavigation.shared.open(todoID.map(DeepLink.todo) ?? .todos)
                } else if content.categoryIdentifier == WeeklyNudge.categoryID {
                    AppNavigation.shared.open(.todos)
                } else {
                    AppNavigation.shared.open(.alarms)
                }
            }

        default:
            break
        }
    }
}

/// Opens the link the app was launched with (a widget tap, a shared note) before SwiftUI draws anything.
final class LaunchLinkSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        let web = connectionOptions.userActivities.first { $0.activityType == NSUserActivityTypeBrowsingWeb }?.webpageURL
        guard let url = connectionOptions.urlContexts.first?.url ?? web else { return }
        MainActor.assumeIsolated { AppNavigation.shared.open(url: url) }
    }
}
