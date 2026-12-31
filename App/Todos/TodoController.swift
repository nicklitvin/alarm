import Foundation
import Observation
import WidgetKit

/// Holds the to-do list. Every change is saved to the App Group, synced to reminders,
/// and refreshes the widget.
@MainActor
@Observable
final class TodoController {
    static let shared = TodoController()

    private(set) var todos: [TodoItem]

    @ObservationIgnored private var syncTask: Task<Void, Never>?

    private init() {
        todos = TodoStorage.load()
        TodoIntentRunner.handler = { id in
            Analytics.tap(.widgetTodoCheckbox)
            await TodoController.shared.toggle(id)
        }
        commit(reloadWidget: false)
    }

    /// Open to-dos in the order on the To-Do tab (drag to rearrange).
    var openTodos: [TodoItem] { todos.filter { !$0.isDone }.inListOrder }
    /// The To-Do tab's sections: no deadline (your order), then deadlines (soonest first).
    var undatedTodos: [TodoItem] { todos.tabSections.todos }
    var deadlineTodos: [TodoItem] { todos.tabSections.deadlines }
    var completedTodos: [TodoItem] {
        todos.filter(\.isDone).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    // MARK: - Editing

    @discardableResult
    func add(title: String, details: String = "", due: Date?) -> TodoItem {
        var todo = TodoItem(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            details: details.trimmingCharacters(in: .whitespacesAndNewlines), due: due)
        todo.sortIndex = todos.filter { !$0.isDone }.sortIndex(forNew: todo)
        todos.append(todo)
        commit()
        return todo
    }

    func update(_ todo: TodoItem) {
        guard let index = todos.firstIndex(where: { $0.id == todo.id }) else { return }
        var todo = todo
        todo.title = todo.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard todos[index] != todo else { return } // nothing changed
        todos[index] = todo
        commit()
    }

    /// Checks a to-do off (or back on). Returns as soon as it's saved and the widget is asked to
    /// refresh: the reminders update in the background, so the widget's check shows right away.
    func toggle(_ id: UUID) async {
        guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
        todos[index].setDone(!todos[index].isDone)
        commit()
    }

    func setDone(_ done: Bool, for id: UUID) async {
        guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
        todos[index].setDone(done)
        await commit().value
    }

    /// "Remind Me in 1 Hour" / "Remind Me Tomorrow" from the notification.
    /// "Remind Me Tomorrow": the deadline moves to the same time the next day.
    func snoozeToNextDay(_ id: UUID) async {
        guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
        todos[index].due = TodoItem.dayLater(than: todos[index].due, now: Date())
        todos[index].setDone(false)
        await commit().value
    }

    func snooze(_ id: UUID, by interval: TimeInterval = 3600) async {
        guard let index = todos.firstIndex(where: { $0.id == id }) else { return }
        todos[index].due = Date().addingTimeInterval(interval)
        todos[index].setDone(false)
        await commit().value
    }

    /// Drag-to-reorder on the To-Do tab (offsets into `undatedTodos`: to-dos with a deadline
    /// stay in deadline order).
    func moveUndated(from source: IndexSet, to destination: Int) {
        let placed = Dictionary(uniqueKeysWithValues: undatedTodos.moving(from: source, to: destination).map { ($0.id, $0.sortIndex) })
        for index in todos.indices {
            if let sortIndex = placed[todos[index].id] { todos[index].sortIndex = sortIndex }
        }
        commit()
    }

    func delete(_ id: UUID) {
        todos.removeAll { $0.id == id }
        commit()
    }

    /// Settings → Delete All To-Dos.
    func deleteAll() {
        todos.removeAll()
        commit()
    }

    func clearCompleted() {
        todos.removeAll(where: \.isDone)
        commit()
    }

    /// Re-applies To-Do notification settings.
    func refreshReminders() {
        commit(reloadWidget: false)
    }

    /// Picks up changes made from the widget while the app wasn't running.
    func reload() {
        let stored = TodoStorage.load()
        guard stored != todos else { return }
        todos = stored
        commit(reloadWidget: false)
    }

    // MARK: - Sync

    @discardableResult
    private func commit(reloadWidget: Bool = true) -> Task<Void, Never> {
        TodoStorage.save(todos)
        if reloadWidget { WidgetCenter.shared.reloadAllTimelines() }
        MenuBarBridge.update()
        Backups.scheduleBackup()

        let previous = syncTask
        let task = Task { @MainActor in
            await previous?.value
            await TodoReminders.sync(AppSettings.hasExtraTabs ? self.todos : [])
        }
        syncTask = task
        return task
    }
}
