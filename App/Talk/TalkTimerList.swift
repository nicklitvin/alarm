import Foundation

/// The Talk tab's own timers: plain countdowns the assistant starts and controls in the chat.
/// They are separate from the Timers tab (no AlarmKit, not in the Timers tab or the widgets) and
/// show only at the top of Talk. Foundation only, so `Tests/run.sh` can test it.
struct TalkTimerList: Codable, Equatable {
    var timers: [TimerItem] = []

    @discardableResult
    mutating func start(seconds: TimeInterval, label: String, now: Date = Date()) -> TimerItem {
        let duration = max(1, seconds.rounded())
        let timer = TimerItem(id: UUID(), label: label.trimmingCharacters(in: .whitespacesAndNewlines),
                              duration: duration, state: .running, fireDate: now.addingTimeInterval(duration),
                              remaining: duration)
        timers.append(timer)
        return timer
    }

    @discardableResult
    mutating func pause(_ id: UUID, now: Date = Date()) -> Bool {
        guard let i = index(id), timers[i].state == .running else { return false }
        timers[i].remaining = timers[i].timeLeft(at: now)
        timers[i].state = .paused
        return true
    }

    @discardableResult
    mutating func resume(_ id: UUID, now: Date = Date()) -> Bool {
        guard let i = index(id), timers[i].state == .paused else { return false }
        timers[i].fireDate = now.addingTimeInterval(timers[i].remaining)
        timers[i].state = .running
        return true
    }

    /// More time: a running timer ends later, a paused one has more left, a finished one counts
    /// down again for the extra time.
    @discardableResult
    mutating func addTime(_ id: UUID, seconds: TimeInterval, now: Date = Date()) -> Bool {
        guard let i = index(id), seconds > 0 else { return false }
        switch timers[i].state {
        case .running:
            timers[i].fireDate = max(timers[i].fireDate, now).addingTimeInterval(seconds)
        case .paused:
            timers[i].remaining += seconds
        case .ringing:
            timers[i].state = .running
            timers[i].fireDate = now.addingTimeInterval(seconds)
        }
        timers[i].duration += seconds
        return true
    }

    /// Cancels a timer, or stops one that's ringing.
    @discardableResult
    mutating func cancel(_ id: UUID) -> Bool {
        guard let i = index(id) else { return false }
        timers.remove(at: i)
        return true
    }

    /// Running timers whose time is up start ringing. Returns those that just did.
    mutating func finish(now: Date = Date()) -> [TimerItem] {
        var done: [TimerItem] = []
        for i in timers.indices where timers[i].state == .running && timers[i].fireDate <= now {
            timers[i].state = .ringing
            done.append(timers[i])
        }
        return done
    }

    /// The timers a request is about: by name ("pasta"), or all of them for "" or "all".
    func matching(_ name: String) -> [TimerItem] {
        let query = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty, !["all", "every", "everything", "timer", "timers", "my timer", "the timer"].contains(query) else { return timers }
        return timers.filter { $0.title.lowercased().contains(query) || $0.label.lowercased().contains(query) }
    }

    /// "Pasta: 4 minutes left", one line per timer, for the assistant.
    func status(now: Date = Date()) -> String {
        guard !timers.isEmpty else { return "No timers." }
        return timers.map { timer in
            switch timer.state {
            case .running: "\(timer.title): \(TimeFormat.durationName(timer.timeLeft(at: now).rounded(.up))) left"
            case .paused: "\(timer.title): paused, \(TimeFormat.durationName(timer.remaining.rounded(.up))) left"
            case .ringing: "\(timer.title): finished, ringing"
            }
        }.joined(separator: "\n")
    }

    private func index(_ id: UUID) -> Int? { timers.firstIndex { $0.id == id } }
}
