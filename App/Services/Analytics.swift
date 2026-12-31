import SwiftUI
import UIKit

/// Counts taps on buttons, so we can see which features get used, and sends the counts to Mixpanel.
///
/// What a tap contains: the button's name (from the fixed list in `AnalyticsEvent`), when it was
/// tapped, the app version, iPhone/iPad/Mac, and a random ID for this install. Never anything you
/// typed, named, set or said, and no location (`ip=0`). The one text it sends is feedback you write
/// for us and send yourself (`sendFeedback`).
///
/// It talks to Mixpanel's web API directly rather than through its SDK, which would add details
/// about the device on its own. Taps made offline wait in a file and go out later.
enum Analytics {
    /// The "Swiss Alarm" Mixpanel project. A project token can only add events, not read them, and
    /// ships inside every app that uses Mixpanel, so it isn't a secret.
    private static let token = "d009353e3fd48d7f7f3e2c2e75b73bb7"
    private static let endpoint = URL(string: "https://api.mixpanel.com/track?ip=0")!

    /// Builds run from Xcode and the App Store screenshot runs would only distort the numbers.
    private static let isEnabled: Bool = {
        #if DEBUG
        return false
        #else
        return !ScreenshotMode.isActive
        #endif
    }()

    /// Everything below is only touched on this queue.
    private static let queue = DispatchQueue(label: "analytics", qos: .utility)
    private static var waiting: [AnalyticsTap] = load()
    private static var isSending = false
    private static var sendIsScheduled = false
    private static var device = "iPhone"
    /// No cookies or cache.
    private static let session = URLSession(configuration: .ephemeral)

    // MARK: - Counting

    /// Call once at launch.
    @MainActor
    static func start() {
        #if targetEnvironment(macCatalyst)
        let name = "Mac"
        #else
        let name = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #endif
        queue.async { device = name }
    }

    /// Counts one tap. Returns right away; safe from any thread.
    static func tap(_ event: AnalyticsEvent) { add(AnalyticsTap(event)) }

    /// Sends what someone wrote to us (Contact Support, or the feedback box), after they tapped Send there.
    static func sendFeedback(_ text: String, as event: AnalyticsEvent = .feedbackSent) { add(AnalyticsTap(feedback: text, event)) }

    private static func add(_ tap: AnalyticsTap) {
        guard isEnabled else { return }
        queue.async {
            waiting.append(tap)
            save()
            // Taps come in bursts: send them together.
            guard !sendIsScheduled else { return }
            sendIsScheduled = true
            queue.asyncAfter(deadline: .now() + 5) {
                sendIsScheduled = false
                send()
            }
        }
    }

    /// The app came to the front: count what was tapped in the widgets, and retry anything unsent.
    static func appBecameActive() {
        guard isEnabled else { return }
        for _ in 0..<WidgetTapCounter.takeTodoChecks() { tap(.widgetTodoCheckbox) }
        queue.async { send() }
    }

    /// The app is leaving the screen: ask for a few more seconds to send what's waiting.
    static func appWentToBackground() {
        guard isEnabled else { return }
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Send usage counts") { expired in
            guard !expired else { return }
            let done = DispatchSemaphore(value: 0)
            queue.async { send { done.signal() } }
            _ = done.wait(timeout: .now() + 10)
        }
    }

    // MARK: - Sending (on `queue`)

    private static func send(completion: @escaping @Sendable () -> Void = {}) {
        waiting = AnalyticsPayload.stillUseful(waiting)
        let batch = Array(waiting.prefix(AnalyticsPayload.batchSize))
        guard !isSending, !batch.isEmpty,
              let body = try? AnalyticsPayload.body(batch, token: token, installID: installID(), version: version, device: device)
        else { return completion() }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/plain", forHTTPHeaderField: "Accept")
        request.httpBody = body
        isSending = true
        session.dataTask(with: request) { _, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode
            queue.async {
                isSending = false
                // Not delivered: kept for the next tap or the next time the app opens.
                guard AnalyticsPayload.isSettled(status: status) else { return completion() }
                let sent = Set(batch.map(\.id))
                waiting.removeAll { sent.contains($0.id) }
                save()
                send(completion: completion) // more than one batch
            }
        }.resume()
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    /// Random, made the first time; deleting the app forgets it.
    private static func installID() -> String {
        let key = "analytics.installID"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    // MARK: - Unsent taps

    private static let file = URL.applicationSupportDirectory.appending(path: "analytics-waiting.json")

    private static func load() -> [AnalyticsTap] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([AnalyticsTap].self, from: data)) ?? []
    }

    private static func save() {
        guard let data = try? JSONEncoder().encode(waiting) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

// MARK: - SwiftUI helpers

extension Binding {
    /// Counts each time the control changes the value (a switch, a picker), never the value itself.
    @MainActor
    func counting(_ event: AnalyticsEvent) -> Binding<Value> {
        Binding(get: { wrappedValue }, set: { newValue, transaction in
            Analytics.tap(event)
            withTransaction(transaction) { wrappedValue = newValue }
        })
    }
}

extension View {
    /// For screens opened by a NavigationLink (which has no action): counts opening it, once.
    func countsOpening(_ event: AnalyticsEvent) -> some View {
        modifier(CountsOpening(event: event))
    }
}

private struct CountsOpening: ViewModifier {
    let event: AnalyticsEvent
    /// Coming back from a screen further in shows this one again: not another tap.
    @State private var counted = false

    func body(content: Content) -> some View {
        content.onAppear {
            guard !counted else { return }
            counted = true
            Analytics.tap(event)
        }
    }
}

extension AppTab {
    var tabEvent: AnalyticsEvent {
        switch self {
        case .alarms: .tabAlarms
        case .timers: .tabTimers
        case .todos: .tabTodos
        case .notes: .tabNotes
        case .calculator: .tabCalculator
        }
    }

    var settingsEvent: AnalyticsEvent {
        switch self {
        case .alarms: .alarmsSettings
        case .timers: .timersSettings
        case .todos: .todosSettings
        case .notes: .notesSettings
        case .calculator: .calculatorSettings
        }
    }

    /// Nil for the calculator, which has nothing to delete.
    var deleteAllEvent: AnalyticsEvent? {
        switch self {
        case .alarms: .settingsDeleteAllAlarms
        case .timers: .settingsDeleteAllTimers
        case .todos: .settingsDeleteAllTodos
        case .notes: .settingsDeleteAllNotes
        case .calculator: nil
        }
    }
}

extension TimerAction {
    /// The buttons on a running timer's Live Activity.
    var analyticsEvent: AnalyticsEvent {
        switch self {
        case .pause: .liveActivityPause
        case .resume: .liveActivityResume
        case .cancel: .liveActivityCancel
        case .extend: .liveActivityExtend
        }
    }
}
