import Foundation
import Observation
import UIKit
import UserNotifications

/// Keeps the Talk tab's timers (`TalkTimerList`): saved, ticking, and with a notification when
/// one ends (so you hear it even if Alarmie isn't open). Only Talk shows them.
@MainActor
@Observable
final class TalkTimerController {
    static let shared = TalkTimerController()

    private(set) var list: TalkTimerList
    var timers: [TimerItem] { list.timers }

    @ObservationIgnored private var ticker: Task<Void, Never>?
    private static let key = "talk.timers.v1"
    static let categoryID = "TALK_TIMER"

    private init() {
        list = AlarmStorage.defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(TalkTimerList.self, from: $0) } ?? TalkTimerList()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    @discardableResult
    func start(seconds: TimeInterval, label: String) async -> TimerItem {
        let timer = list.start(seconds: seconds, label: label)
        save()
        await Self.ensureNotificationsAllowed()
        schedule(timer)
        return timer
    }

    func pause(_ id: UUID) {
        guard list.pause(id) else { return }
        unschedule(id)
        save()
    }

    func resume(_ id: UUID) {
        guard list.resume(id) else { return }
        schedule(id)
        save()
    }

    func addTime(_ id: UUID, seconds: TimeInterval) {
        guard list.addTime(id, seconds: seconds) else { return }
        schedule(id)
        save()
    }

    /// Cancels a timer, or stops one that's ringing.
    func cancel(_ id: UUID) {
        guard list.cancel(id) else { return }
        unschedule(id)
        save()
    }

    func matching(_ name: String) -> [TimerItem] { list.matching(name) }
    func status() -> String { list.status() }

    // MARK: - Private

    private func tick() {
        guard !list.finish().isEmpty else { return }
        save()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(list) else { return }
        AlarmStorage.defaults.set(data, forKey: Self.key)
    }

    private func schedule(_ id: UUID) {
        if let timer = list.timers.first(where: { $0.id == id }) { schedule(timer) }
    }

    /// "Time's up" when it ends (as a banner with sound, even while Alarmie is open).
    private func schedule(_ timer: TimerItem) {
        unschedule(timer.id)
        guard timer.state == .running else { return }
        let content = UNMutableNotificationContent()
        content.title = timer.title
        content.body = "Time's up (timer from Talk)"
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = Self.categoryID
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, timer.fireDate.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.notificationID(timer.id), content: content, trigger: trigger))
    }

    private func unschedule(_ id: UUID) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID(id)])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID(id)])
    }

    private static func notificationID(_ id: UUID) -> String { "alarmie.talktimer.\(id.uuidString)" }

    private static func ensureNotificationsAllowed() async {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
    }
}
