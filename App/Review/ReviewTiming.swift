import Foundation

/// When to ask "Enjoying Skip Alarm?": after a few things went well, a while after the last of them,
/// and rarely. (`ReviewPrompt` also waits until you're not in the middle of something.)
struct ReviewTiming: Codable, Equatable {
    /// Something that just went well.
    enum Moment {
        case alarm, timer, note

        /// How long to leave you alone after it. An alarm just woke you up.
        var wait: TimeInterval { self == .alarm ? 10 * 60 : 30 }
    }

    static let momentsNeeded = 3
    /// Get to know the app first.
    static let timeBeforeFirst: TimeInterval = 3 * 86_400
    static let timeBetween: TimeInterval = 120 * 86_400
    /// For as long as the app is installed.
    static let mostAsks = 3
    /// No quiet time came within a day: wait for the next good moment instead.
    static let staysFresh: TimeInterval = 86_400

    private(set) var firstUse: Date
    /// Since the last time it asked.
    private(set) var moments = 0
    private(set) var readyAt: Date?
    private(set) var asks = 0
    private(set) var lastAsked: Date?
    /// You said you like it: never asks again.
    private(set) var isDone = false

    /// `returning`: the app was already in use before it kept track of this.
    init(now: Date = Date(), returning: Bool = false) {
        firstUse = returning ? now.addingTimeInterval(-Self.timeBeforeFirst) : now
    }

    mutating func happened(_ moment: Moment, now: Date = Date()) {
        moments += 1
        readyAt = max(readyAt ?? .distantPast, now.addingTimeInterval(moment.wait))
    }

    func isDue(now: Date = Date()) -> Bool {
        guard !isDone, asks < Self.mostAsks, moments >= Self.momentsNeeded,
              now.timeIntervalSince(firstUse) >= Self.timeBeforeFirst,
              let readyAt, now >= readyAt, now.timeIntervalSince(readyAt) < Self.staysFresh else { return false }
        return lastAsked.map { now.timeIntervalSince($0) >= Self.timeBetween } ?? true
    }

    mutating func asked(now: Date = Date()) {
        asks += 1
        lastAsked = now
        moments = 0
        readyAt = nil
    }

    mutating func likedIt() { isDone = true }
}

/// What someone wrote about what they don't like. The only typed text the app ever sends, and only
/// when they tap Send.
enum FeedbackText {
    static let maxLength = 500
    /// Mixpanel cuts off longer values.
    static let pieceBytes = 255

    static func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }

    /// `message`, and `message_2`, `message_3`… for what doesn't fit in one value.
    static func properties(_ text: String) -> [String: String] {
        var pieces = [""]
        var bytes = 0
        for character in clean(text) {
            let size = String(character).utf8.count
            if bytes > 0, bytes + size > pieceBytes { pieces.append(""); bytes = 0 }
            pieces[pieces.count - 1].append(character)
            bytes += size
        }
        return Dictionary(uniqueKeysWithValues: pieces.enumerated().map { ($0 == 0 ? "message" : "message_\($0 + 1)", $1) })
    }
}
