import Foundation

/// A place in the app, as a URL (alarmapp://alarm/<id>, alarmapp://todos, …).
/// Widgets, notifications and the Mac menu bar use it to open exactly what was tapped.
enum DeepLink: Hashable, Sendable {
    case alarms
    case alarm(UUID)
    case timers
    case todos
    case todo(UUID)
    case notes
    case note(UUID)
    /// A new, empty note, ready to type (the Up Next widget's note button).
    case newNote
    /// The Timers tab with New Timer open (the Up Next widget's timer button).
    case newTimer
    case calculator

    static let scheme = "alarmapp"

    /// Opens Alarms, the one tab that doesn't need Extra Tabs.
    var isAboutAlarms: Bool {
        switch self {
        case .alarms, .alarm: true
        default: false
        }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .alarms: components.host = "alarms"
        case .alarm(let id): components.host = "alarm"; components.path = "/" + id.uuidString
        case .timers: components.host = "timers"
        case .todos: components.host = "todos"
        case .todo(let id): components.host = "todo"; components.path = "/" + id.uuidString
        case .notes: components.host = "notes"
        case .note(let id): components.host = "note"; components.path = "/" + id.uuidString
        case .newNote: components.host = "new-note"
        case .newTimer: components.host = "new-timer"
        case .calculator: components.host = "calculator"
        }
        return components.url!
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let host = url.host?.lowercased() else { return nil }
        let id = UUID(uuidString: url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        switch (host, id) {
        case ("alarms", _): self = .alarms
        case ("alarm", let id?): self = .alarm(id)
        case ("alarm", nil): self = .alarms
        case ("timers", _), ("timer", _): self = .timers
        case ("todos", _): self = .todos
        case ("todo", let id?): self = .todo(id)
        case ("todo", nil): self = .todos
        case ("notes", _): self = .notes
        case ("note", let id?): self = .note(id)
        case ("note", nil): self = .notes
        case ("new-note", _): self = .newNote
        case ("new-timer", _): self = .newTimer
        case ("calculator", _): self = .calculator
        default: return nil
        }
    }
}

extension UpNextItem {
    /// Where tapping this item in the widget goes: its tab (Alarms or To-Do).
    var deepLink: DeepLink {
        switch kind {
        case .alarmSoon, .nextAlarm: .alarms
        case .todo: .todos
        }
    }
}
