import Observation
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Decides when "Enjoying Skip Alarm?" comes up. `ReviewTiming` says whether it's time at all; this
/// adds "not now": it waits until the app has been left alone for a few seconds with nothing open,
/// nothing being typed and no timer about to ring.
@MainActor
@Observable
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    static let appStorePage = URL(string: "https://apps.apple.com/app/id6833319431?action=write-review")!
    private static let key = "review.timing"
    /// No touches for this long.
    private static let quietTime: TimeInterval = 8

    var isShowing = false

    @ObservationIgnored private var timing = ReviewTiming()
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var busyUntilNow = Date()
    @ObservationIgnored private var openNotes: Set<UUID> = []
    /// What's New or an update already came up since the app was opened: that's enough for one visit.
    @ObservationIgnored private var visitIsTaken = false
    @ObservationIgnored private weak var watchedWindow: UIWindow?

    /// Screenshot runs stay clear of it, unless one is launched to photograph it (`-review.timing`).
    private let isEnabled = !ScreenshotMode.isActive || ProcessInfo.processInfo.arguments.contains("-\(ReviewPrompt.key)")

    /// Call once at launch, before What's New notes the version.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        let defaults = UserDefaults.standard
        if let saved = defaults.string(forKey: Self.key), let old = try? JSONDecoder().decode(ReviewTiming.self, from: Data(saved.utf8)) {
            timing = old
        } else {
            timing = ReviewTiming(returning: defaults.string(forKey: "updates.lastSeenVersion") != nil)
            save()
        }
    }

    func happened(_ moment: ReviewTiming.Moment) {
        start()
        timing.happened(moment)
        save()
    }

    func noteOpened(_ id: UUID) { openNotes.insert(id) }
    func noteClosed(_ id: UUID) { openNotes.remove(id) }

    // MARK: - Finding a quiet moment

    /// Runs while the app is in front.
    func watch() async {
        guard isEnabled else { return }
        start()
        busyUntilNow = Date() // never right as the app opens
        while !Task.isCancelled {
            watchTouches()
            askIfQuiet()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func appWentToBackground() { visitIsTaken = false }

    private func askIfQuiet() {
        let updates = UpdateChecker.shared
        if !updates.whatsNew.isEmpty || updates.updatePrompt != nil { visitIsTaken = true }
        guard !isShowing, !visitIsTaken, timing.isDue() else { return }
        if isBusy { busyUntilNow = Date() }
        guard Date().timeIntervalSince(busyUntilNow) >= Self.quietTime else { return }
        timing.asked()
        save()
        isShowing = true
        Analytics.tap(.reviewAsked)
    }

    private var isBusy: Bool {
        guard UIApplication.shared.applicationState == .active, let root = watchedWindow?.rootViewController else { return true }
        let now = Date()
        return root.isPresentingSomething
            || UIResponder.isTyping
            || !openNotes.isEmpty
            || AppNavigation.shared.tab == .calculator
            || Purchases.shared.isWorking
            || StopwatchController.shared.stopwatch.isRunning
            || TimerController.shared.timers.contains {
                $0.state == .ringing || ($0.state == .running && $0.timeLeft(at: now) < 60)
            }
    }

    private func watchTouches() {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow
        guard let window, window !== watchedWindow else { return }
        watchedWindow = window
        window.addGestureRecognizer(TouchWatcher { [weak self] in self?.busyUntilNow = Date() })
    }

    // MARK: - Answers

    func likesIt() {
        Analytics.tap(.reviewYes)
        timing.likedIt()
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(timing) else { return }
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }
}

/// Notices every touch without getting in its way.
private final class TouchWatcher: UIGestureRecognizer {
    private let onTouch: () -> Void

    init(onTouch: @escaping () -> Void) {
        self.onTouch = onTouch
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch()
        state = .failed
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

private extension UIViewController {
    /// A sheet, an alert or a menu is up, here or further in.
    var isPresentingSomething: Bool {
        presentedViewController != nil || children.contains(where: \.isPresentingSomething)
    }
}

private extension UIResponder {
    private weak static var first: UIResponder?

    /// The cursor is in a text field, with or without the keyboard on screen.
    static var isTyping: Bool {
        first = nil
        UIApplication.shared.sendAction(#selector(noteAsFirst), to: nil, from: nil, for: nil)
        return first is any UITextInput
    }

    @objc private func noteAsFirst() { UIResponder.first = self }
}
