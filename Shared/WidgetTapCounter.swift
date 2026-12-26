import Foundation

/// To-dos checked off in a widget while the app isn't running: the widget only adds one to a
/// number here, and the app counts them the next time it opens (see Analytics).
enum WidgetTapCounter {
    private static let key = "analytics.widgetTodoChecks"

    static func addTodoCheck() {
        AlarmStorage.defaults.set(AlarmStorage.defaults.integer(forKey: key) + 1, forKey: key)
    }

    /// How many since the last time, starting again from zero.
    static func takeTodoChecks() -> Int {
        let count = AlarmStorage.defaults.integer(forKey: key)
        if count > 0 { AlarmStorage.defaults.removeObject(forKey: key) }
        return min(max(count, 0), 200)
    }
}
