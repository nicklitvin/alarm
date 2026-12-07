import Foundation
import FoundationModels
import Observation

struct ChatMessage: Identifiable, Hashable {
    enum Role: Hashable {
        case user, assistant, event(systemImage: String), error
    }

    let id = UUID()
    let role: Role
    let text: String
    /// Tapping an event opens the alarm, to-do or note it's about.
    var link: ChatLink? = nil
}

extension ChatMessage {
    var snapshot: TalkSnapshotMessage {
        switch role {
        case .user: TalkSnapshotMessage(role: .user, text: text)
        case .assistant: TalkSnapshotMessage(role: .assistant, text: text)
        case .event: TalkSnapshotMessage(role: .event, text: text)
        case .error: TalkSnapshotMessage(role: .error, text: text)
        }
    }
}

/// The Talk tab's conversation with Apple's on-device model, by text or by voice.
@MainActor
@Observable
final class TalkModel {
    static let shared = TalkModel()

    private(set) var messages: [ChatMessage] = [] {
        // Keeps the Control Center popup's copy of the conversation current.
        didSet { TalkSnapshot.save(messages.map(\.snapshot)) }
    }
    private(set) var isResponding = false
    /// Why Ask Me Anything can't be used on this device, if it can't. Talk is then switched off
    /// (no message field, no Live Talk) and says why.
    private(set) var unavailable: TalkUnavailable?
    var unavailableReason: String? { unavailable?.message }
    /// Brief hint shown after a sentence was ignored for lacking the wake word.
    private(set) var ignoredHint: String?
    /// True for a few seconds after only the wake word was said: the next sentence needs no wake word.
    private(set) var awaitingFollowUp = false

    var draft = ""
    let voice = LiveVoice()

    @ObservationIgnored private var session: LanguageModelSession?
    @ObservationIgnored private var lastActivity = Date.distantPast
    /// The custom instructions the current session was started with.
    @ObservationIgnored private var sessionCustomInstructions = ""
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var followUpDeadline: Date?
    @ObservationIgnored private var hintTask: Task<Void, Never>?

    /// Start a fresh conversation after this much inactivity (keeps context small and the clock fresh).
    private static let sessionLifetime: TimeInterval = 10 * 60
    private static let followUpWindow: TimeInterval = 8

    private init() {
        voice.onUtterance = { [weak self] sentence in
            await self?.handleSpoken(sentence)
        }
        // Read fresh each time, so a wake word changed by voice applies right away.
        voice.contextualStrings = { TalkSettings.activeWakeWord.map { [$0] } ?? [] }
    }

    // MARK: - Lifecycle

    /// Checks model availability and warms the model up so the first reply is fast.
    func prepare() {
        unavailable = TalkUnavailable.current()
        guard unavailable == nil else {
            if isLive { toggleLive() }
            return
        }
        currentSession().prewarm()
    }

    var isLive: Bool { voice.phase != .off }

    /// Starts Live Talk (used by the Control Center button). Waits a moment so the app is
    /// fully in the foreground before the microphone starts.
    func startLive() {
        guard !isLive else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !isLive { toggleLive() }
        }
    }

    func toggleLive() {
        if isLive {
            voice.stop()
            awaitingFollowUp = false
        } else {
            // Switched off on devices that can't run the model; the tab says why.
            unavailable = TalkUnavailable.current()
            guard unavailable == nil else { return }
            Task { await voice.start() }
        }
    }

    func clear() {
        messages.removeAll()
        session = nil
        awaitingFollowUp = false
    }

    // MARK: - Input

    /// Typed messages always get a reply (the wake word only applies to Live Talk).
    func sendDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        Task { _ = await respond(to: text) }
    }

    private func handleSpoken(_ sentence: String) async {
        var request = sentence

        if let wakeWord = TalkSettings.activeWakeWord {
            if let deadline = followUpDeadline, deadline > .now {
                // They said just the wake word a moment ago; this is the actual request.
                endFollowUp()
            } else if let rest = WakeWord.strip(wakeWord, from: sentence) {
                guard !rest.isEmpty else {
                    beginFollowUp()
                    if TalkSettings.speakReplies { voice.speak("Yes?") } else { voice.resumeListening() }
                    return
                }
                request = rest
            } else {
                showIgnoredHint("Ignored. Start with “\(wakeWord)”")
                voice.resumeListening()
                return
            }
        }

        let reply = await respond(to: request)
        if let reply, TalkSettings.speakReplies {
            voice.speak(reply)
        } else {
            voice.resumeListening()
        }
    }

    // MARK: - Model

    /// Sends a message to the model and returns its reply. Requests run one at a time.
    @discardableResult
    func respond(to text: String) async -> String? {
        messages.append(ChatMessage(role: .user, text: text))

        let previous = queue
        let work = Task { @MainActor () -> String? in
            await previous?.value
            isResponding = true
            defer { isResponding = false }
            do {
                let reply = try await ask(text)
                messages.append(ChatMessage(role: .assistant, text: reply))
                return reply
            } catch {
                let message = Self.describe(error)
                messages.append(ChatMessage(role: .error, text: message))
                return message
            }
        }
        queue = Task { _ = await work.value }
        return await work.value
    }

    func addEvent(_ text: String, systemImage: String, link: ChatLink? = nil) {
        messages.append(ChatMessage(role: .event(systemImage: systemImage), text: text, link: link))
    }

    private func ask(_ text: String) async throws -> String {
        if let reason = TalkUnavailable.current() {
            unavailable = reason
            return reason.message
        }
        do {
            return try await currentSession().respond(to: text).content
        } catch let error as LanguageModelSession.GenerationError {
            guard case .exceededContextWindowSize = error else { throw error }
            // The conversation got too long for the small model: start over and retry once.
            session = nil
            return try await currentSession().respond(to: text).content
        }
    }

    private func currentSession() -> LanguageModelSession {
        // A change to the custom instructions starts a fresh session so they apply right away.
        if let session, Date().timeIntervalSince(lastActivity) < Self.sessionLifetime,
           sessionCustomInstructions == TalkSettings.customInstructions {
            lastActivity = .now
            return session
        }
        let fresh = LanguageModelSession(
            // Its only tools are its own timers, which live in this chat (TalkTimerController),
            // not in the Timers tab. They show as cards at the top of the Talk screen.
            tools: [SetTimerTool(), ControlTimersTool()],
            instructions: Self.instructions()
        )
        session = fresh
        sessionCustomInstructions = TalkSettings.customInstructions
        lastActivity = .now
        return fresh
    }

    private static func instructions() -> String {
        let now = Date().formatted(.dateTime.weekday(.wide).month(.wide).day().year().hour().minute())
        return """
        You are a friendly, knowledgeable assistant called Ask Me Anything, inside the Alarmie app.
        Answer any question the user asks, on any topic: facts, explanations, advice, ideas, \
        writing, math, recipes, trivia or just conversation. Give a real, direct answer; don't \
        redirect them elsewhere or refuse because a topic isn't about the app.
        You also have your own countdown timers, which live in this chat (not in the app's Timers \
        tab): start one with setTimer (length in seconds), and check, pause, resume, add time to \
        or cancel them with controlTimers. Running timers show at the top of the screen.
        Reply in plain text with no markdown, tables or emoji, because replies may be read aloud. \
        Keep answers short unless the user asks for detail.
        Rules for timers:
        - "Set a timer for 10 minutes" or "pasta timer for 9 minutes" means setTimer.
        - "Stop", "cancel", "pause", "resume", "add 2 minutes" or "how long is left" means \
        controlTimers with the matching action.
        - Only say a timer changed if the tool's result confirms it.
        The current date and time is \(now).
        """ + customInstructionsBlock()
    }

    /// The user's custom instructions from Talk settings, if any.
    private static func customInstructionsBlock() -> String {
        let custom = TalkSettings.customInstructions
        guard !custom.isEmpty else { return "" }
        return """

        The user's own instructions, for every conversation and reply. Follow them, as long as \
        they don't stop you from using your timers correctly or from being truthful about what was done:
        \(custom)
        """
    }

    // MARK: - Helpers

    private func beginFollowUp() {
        followUpDeadline = Date().addingTimeInterval(Self.followUpWindow)
        awaitingFollowUp = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.followUpWindow))
            guard let self, let deadline = self.followUpDeadline, deadline <= .now else { return }
            self.endFollowUp()
        }
    }

    private func endFollowUp() {
        followUpDeadline = nil
        awaitingFollowUp = false
    }

    private func showIgnoredHint(_ text: String) {
        ignoredHint = text
        hintTask?.cancel()
        hintTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.ignoredHint = nil
        }
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation:
                return "Sorry, I can't help with that."
            case .assetsUnavailable:
                return "The on-device model isn't available right now."
            default:
                break
            }
        }
        return "Something went wrong. Please try again."
    }
}

/// Why Ask Me Anything can't run here. It needs Apple Intelligence's on-device model, which only
/// some devices have (iPhone 15 Pro and newer, and iPads and Macs with an M-series chip).
struct TalkUnavailable: Equatable {
    let title: String
    let message: String
    let systemImage: String
    /// Worth trying again later (the model is downloading, or Apple Intelligence can be turned on).
    let canRetry: Bool

    static func current() -> TalkUnavailable? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return TalkUnavailable(
                title: "Not Available on This Device",
                message: "Ask Me Anything runs Apple Intelligence's on-device model, which this device can't run. It needs an iPhone 15 Pro or newer, or an iPad or Mac with an M-series chip. Everything else in Alarmie works as usual.",
                systemImage: "iphone.slash", canRetry: false)
        case .unavailable(.appleIntelligenceNotEnabled):
            return TalkUnavailable(
                title: "Turn On Apple Intelligence",
                message: "Ask Me Anything runs on Apple Intelligence. Turn it on in Settings → Apple Intelligence & Siri, then come back.",
                systemImage: "apple.intelligence", canRetry: true)
        case .unavailable(.modelNotReady):
            return TalkUnavailable(
                title: "Getting Ready",
                message: "Apple Intelligence is still downloading its model. Ask Me Anything will work once it's done; try again in a few minutes.",
                systemImage: "arrow.down.circle", canRetry: true)
        case .unavailable:
            return TalkUnavailable(
                title: "Not Available Right Now",
                message: "Apple Intelligence's on-device model isn't available right now. Try again later.",
                systemImage: "apple.intelligence", canRetry: true)
        @unknown default:
            return TalkUnavailable(
                title: "Not Available Right Now",
                message: "Apple Intelligence's on-device model isn't available right now. Try again later.",
                systemImage: "apple.intelligence", canRetry: true)
        }
    }
}
