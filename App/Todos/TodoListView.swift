import SwiftUI

/// Which text field is being typed in. One focus for the whole list, so tapping off or pressing
/// Return ends editing everywhere.
enum TodoField: Hashable {
    case title(UUID), details(UUID)

    var todoID: UUID? {
        switch self {
        case .title(let id), .details(let id): id
        }
    }
}

struct TodoListView: View {
    @Environment(TodoController.self) private var controller
    @State private var editing: TodoItem?
    /// The to-do whose time was tapped: a small sheet with just the deadline.
    @State private var editingDue: TodoItem?
    /// The Add To-Do sheet, like Add Alarm and New Timer.
    @State private var addingNew = false
    /// Not a FocusState: the fields are text views (for links), which keep it up to date.
    @State private var focus: TodoField?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                list(now: context.date)
            }
            .navigationTitle("To-Do")
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(title: "To-Do", tab: .todos) { now in
                    let open = controller.openTodos
                    let overdue = open.filter { $0.isOverdue(at: now) }.count
                    if open.isEmpty { return nil }
                    return overdue > 0 ? "\(overdue) overdue · \(open.count) left" : "\(open.count) left"
                }
            }
            .safeAreaInset(edge: .bottom) {
                if focus == nil {
                    AdSlot(tab: .todos) {
                        BottomActionButton(title: "New To-Do", systemImage: "plus") {
                            Analytics.tap(.todoNew)
                            addingNew = true
                        }
                    }
                        .transition(.opacity)
                }
            }
            .animation(.snappy, value: focus == nil)
            .sheet(item: $editing) { todo in
                TodoEditorView(todo: todo)
            }
            .sheet(item: $editingDue) { todo in
                DueSheet(todo: todo)
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $addingNew) {
                NewTodoSheet()
            }
            // A widget tap or notification closes these sheets (unless it opens a to-do itself).
            .onChange(of: AppNavigation.shared.linkOpenCount) {
                addingNew = false
                editingDue = nil
                if AppNavigation.shared.pendingTodoID == nil { editing = nil }
            }
            .task(id: AppNavigation.shared.pendingTodoID) {
                // Opened from a widget, notification or chat event: show that to-do.
                guard let id = AppNavigation.shared.pendingTodoID else { return }
                AppNavigation.shared.pendingTodoID = nil
                focus = nil
                if let todo = controller.todos.first(where: { $0.id == id }) { editing = todo }
            }
        }
        .tint(.orange)
    }

    @ViewBuilder
    private func list(now: Date) -> some View {
        if horizontalSizeClass == .regular {
            // iPad and the Mac: your to-dos (and Completed) on the left, Deadlines on the right.
            HStack(spacing: 0) {
                styled(List {
                    undatedRows(now: now)
                    completedSection(now: now)
                    tapToStopEditing
                })
                Divider()
                styled(List {
                    Section {
                        if controller.deadlineTodos.isEmpty {
                            Text("No deadlines")
                                .foregroundStyle(.secondary)
                                .listRowBackground(Color.clear)
                        }
                        ForEach(controller.deadlineTodos) { todo in
                            row(todo, now: now)
                        }
                    } header: {
                        sectionHeader("Deadlines")
                    }
                    tapToStopEditing
                })
            }
            .overlay {
                if controller.todos.isEmpty {
                    ContentUnavailableView("Nothing To Do", systemImage: "checklist")
                        .allowsHitTesting(false)
                }
            }
        } else {
            styled(List {
                undatedRows(now: now)

                // To-dos with a deadline, below them: soonest first.
                if !controller.deadlineTodos.isEmpty {
                    Section {
                        ForEach(controller.deadlineTodos) { todo in
                            row(todo, now: now)
                        }
                    } header: {
                        sectionHeader("Deadlines")
                    }
                }

                completedSection(now: now)
                tapToStopEditing
            })
            .overlay {
                if controller.todos.isEmpty {
                    ContentUnavailableView("Nothing To Do", systemImage: "checklist")
                        .allowsHitTesting(false)
                }
            }
        }
    }

    /// To-dos without a deadline, in your order: press and hold one, then drag it.
    private func undatedRows(now: Date) -> some View {
        ForEach(controller.undatedTodos) { todo in
            row(todo, now: now)
        }
        .onMove { source, destination in
            Analytics.tap(.todoReorder)
            controller.moveUndated(from: source, to: destination)
        }
    }

    @ViewBuilder
    private func completedSection(now: Date) -> some View {
        if !controller.completedTodos.isEmpty {
            Section {
                ForEach(controller.completedTodos) { todo in
                    row(todo, now: now)  // same size as open to-dos
                }
            } header: {
                sectionHeader("Completed") { Analytics.tap(.todoClearCompleted); withAnimation { controller.clearCompleted() } }
            }
        }
    }

    /// Empty space below the rows: tapping it stops editing.
    private var tapToStopEditing: some View {
        Color.clear
            .frame(height: 240)
            .contentShape(Rectangle())
            .onTapGesture { focus = nil }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// The look every to-do list shares: plain rows on the tab's gray.
    private func styled<Content: View>(_ list: List<Never, Content>) -> some View {
        list
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .environment(\.defaultMinListRowHeight, 0)
            .scrollDismissesKeyboard(.immediately)
            .animation(.snappy, value: controller.todos)
    }

    /// "Deadlines" and "Completed" (with Clear) above their rows.
    private func sectionHeader(_ title: String, clear: (() -> Void)? = nil) -> some View {
        HStack {
            Text(title)
            Spacer()
            if let clear {
                Button("Clear", action: clear)
                    .font(.footnote.weight(.semibold))
                    .textCase(nil)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.top, 12)
    }

    private func row(_ todo: TodoItem, now: Date) -> some View {
        TodoRow(todo: todo, now: now, focus: $focus) {
            focus = nil
            editingDue = todo
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 7, leading: 20, bottom: 7, trailing: 16))
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                Analytics.tap(.todoDelete)
                controller.delete(todo.id)
            }
                .tint(.red) // red like the other tabs (the app's orange tint would win otherwise)
            // Later, like the reminder's notification buttons.
            if !todo.isDone {
                Button("Tomorrow", systemImage: "sunrise") { Analytics.tap(.todoSwipeTomorrow); Task { await controller.snoozeToNextDay(todo.id) } }
                    .tint(.indigo)
                Button("1 Hour", systemImage: "clock.arrow.circlepath") { Analytics.tap(.todoSwipeOneHour); Task { await controller.snooze(todo.id) } }
                    .tint(.orange)
            }
        }
        .swipeActions(edge: .leading) {
            Button(todo.isDone ? "Undo" : "Done", systemImage: todo.isDone ? "arrow.uturn.backward" : "checkmark") {
                Analytics.tap(.todoSwipeDone)
                Task { await controller.toggle(todo.id) }
            }
            .tint(.orange)
        }
    }
}

// MARK: - Row

/// A to-do you edit right in the list, like Reminders: a checkbox and its text. Tap the text to
/// type; Return or tapping elsewhere finishes. While editing, the calendar button opens just the
/// deadline (the same small sheet as tapping the time).
private struct TodoRow: View {
    @Environment(TodoController.self) private var controller
    let todo: TodoItem
    let now: Date
    @Binding var focus: TodoField?
    let onShowDue: () -> Void

    @State private var title: String
    @State private var details: String

    init(todo: TodoItem, now: Date, focus: Binding<TodoField?>,
         onShowDue: @escaping () -> Void) {
        self.onShowDue = onShowDue
        self.todo = todo
        self.now = now
        _focus = focus
        _title = State(initialValue: todo.title)
        _details = State(initialValue: todo.details)
    }

    private var isEditing: Bool { focus?.todoID == todo.id }

    /// Whether `field` is the one being typed in.
    private func focusBinding(_ field: TodoField) -> Binding<Bool> {
        Binding(get: { focus == field }, set: { typing in
            if typing { focus = field } else if focus == field { focus = nil }
        })
    }

    var body: some View {
        let overdue = todo.isOverdue(at: now)
        // The circle is centered on the title's first line: both are top-aligned in boxes of
        // known height (the circle's box is the first line's height plus a little).
        HStack(alignment: .top, spacing: 12) {
            Button {
                Analytics.tap(.todoCheckbox)
                Task { await controller.toggle(todo.id) }
            } label: {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(todo.isDone ? Color.orange : (overdue ? Color.red : Color.secondary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .sensoryFeedback(.success, trigger: todo.isDone) { _, done in done }
            .accessibilityLabel(todo.isDone ? "Mark as not done" : "Mark as done")

            VStack(alignment: .leading, spacing: 2) {
                // Text views rather than TextFields, so links show as a blue "link" (tap to open).
                // Return finishes the title; in the details it starts a new line.
                LinkTextField(text: $title, isFocused: focusBinding(.title(todo.id)), placeholder: "To-Do",
                              font: .preferredFont(forTextStyle: .body),
                              textColor: todo.isDone ? .secondaryLabel : .label,
                              strikethrough: todo.isDone) { focus = nil }
                    .linkPlaceholder("To-Do", font: .body, showing: title.isEmpty)

                if isEditing || !todo.trimmedDetails.isEmpty {
                    LinkTextField(text: $details, isFocused: focusBinding(.details(todo.id)), placeholder: "Add details",
                                  font: .preferredFont(forTextStyle: .subheadline),
                                  textColor: .secondaryLabel, allowsNewlines: true)
                        .linkPlaceholder("Add details", font: .subheadline, showing: details.isEmpty)
                }

                if let due = todo.due, !todo.isDone {
                    // Tapping the time opens just the deadline, in a small sheet.
                    Button {
                        Analytics.tap(.todoOpenDeadline)
                        onShowDue()
                    } label: {
                        // Icon right next to the time (a Label leaves a wide gap).
                        HStack(spacing: 3) {
                            Image(systemName: overdue ? "exclamationmark.circle.fill" : "clock")
                            Text(TimeFormat.dueDescription(due, relativeTo: now))
                        }
                        .font(.caption)
                        .foregroundStyle(overdue ? Color.red : Color.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.top, 3) // first line (22 pt) centered on the circle (28 pt)
            // The text takes all the width up to the calendar button (a Spacer beside it would
            // take half, as both stretch).
            .frame(maxWidth: .infinity, alignment: .leading)

            if isEditing {
                Button {
                    Analytics.tap(.todoCalendarButton)
                    commit()
                    onShowDue()
                } label: {
                    Image(systemName: "calendar")
                        .font(.title3)
                        .foregroundStyle(.orange)
                        .frame(height: 28) // level with the circle and the first line
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Deadline")
                .transition(.opacity)
            }
        }
        .animation(.snappy, value: isEditing)
        .onChange(of: focus) { old, new in
            // Left this row's fields: save.
            if old?.todoID == todo.id, new?.todoID != todo.id { commit() }
        }
        .onChange(of: todo) { _, updated in
            // Changes from elsewhere (widget, the details sheet) while not typing here.
            if !isEditing {
                title = updated.title
                details = updated.details
            }
        }
    }

    /// Saves typed changes. An emptied title puts the old one back.
    private func commit() {
        let newTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let newDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newTitle.isEmpty else {
            title = todo.title
            return
        }
        guard newTitle != todo.title || newDetails != todo.trimmedDetails else { return }
        var updated = todo
        updated.title = newTitle
        updated.details = newDetails
        controller.update(updated)
    }
}

// MARK: - New to-do

/// "New To-Do": a sheet like Add Alarm and New Timer, with the big Add button at the bottom.
/// Swipe down to cancel.
private struct NewTodoSheet: View {
    @Environment(TodoController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var hasDeadline = false
    @State private var deadline = QuickTime.nextDefault().roundedToMinutes(5)
    @State private var calendarOpen = false
    @FocusState private var titleFocused: Bool

    private var canAdd: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                        .font(.body.weight(.medium))
                        .focused($titleFocused)
                        .submitLabel(.done)
                    TextField("Details (optional)", text: $details, axis: .vertical)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1...4)
                }

                Section {
                    Toggle("Deadline", isOn: $hasDeadline.counting(.newTodoDeadline).animation(.snappy))
                    if hasDeadline {
                        TimeOfDayChips(date: $deadline)
                            .padding(.vertical, 4)
                        DeadlineDateTimeRows(date: $deadline, calendarOpen: $calendarOpen)
                    }
                } footer: {
                    if hasDeadline {
                        Text("You'll get a notification when it's due.")
                    }
                }
            }
            .scrollsToCalendar(calendarOpen)
            .onChange(of: hasDeadline) { calendarOpen = false }
            .navigationTitle("New To-Do")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                BottomActionButton(title: "Add To-Do", systemImage: "plus", action: add)
                    .disabled(!canAdd)
            }
            .onAppear { titleFocused = true }
        }
        .tint(.orange)
    }

    private func add() {
        guard canAdd else { return }
        Analytics.tap(.newTodoAdd)
        // Web addresses become links (shown as a blue "link" in the list).
        controller.add(title: LinkText.linkify(title), details: LinkText.linkify(details), due: hasDeadline ? deadline : nil)
        dismiss()
    }
}

/// The small sheet from tapping a to-do's time: quick times, date and time, nothing else.
/// Saves as you change it; swipe down to close.
struct DueSheet: View {
    @Environment(TodoController.self) private var controller
    @Environment(\.dismiss) private var dismiss

    private func laterButton(_ title: String, systemImage: String, event: AnalyticsEvent, action: @escaping () async -> Void) -> some View {
        Button {
            Analytics.tap(event)
            Task {
                await action()
                dismiss()
            }
        } label: {
            // The same chips as the quick times above, in a regular row of the sheet.
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundStyle(.orange)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
        }
        .buttonStyle(.plain)
    }
    let todo: TodoItem
    @State private var date: Date
    @State private var calendarOpen = false

    init(todo: TodoItem) {
        self.todo = todo
        _date = State(initialValue: (todo.due ?? QuickTime.nextDefault()).roundedToMinutes(5))
    }

    var body: some View {
        Form {
            Section {
                TimeOfDayChips(date: $date)
                    .padding(.vertical, 4)
                DeadlineDateTimeRows(date: $date, calendarOpen: $calendarOpen)
            }
            // Remind me later, like the reminder's notification buttons.
            Section {
                HStack(spacing: 6) {
                    laterButton("In 1 Hour", systemImage: "clock.arrow.circlepath", event: .deadlineOneHour) { await controller.snooze(todo.id) }
                    laterButton("Tomorrow", systemImage: "sunrise", event: .deadlineTomorrow) { await controller.snoozeToNextDay(todo.id) }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Remind Me")
            } footer: {
                Text("Tomorrow is a day after the deadline.")
            }

            // Only when there is one to take off (this used to live in the full editor).
            if controller.todos.first(where: { $0.id == todo.id })?.due != nil {
                Section {
                    Button("Remove Deadline") {
                        Analytics.tap(.deadlineRemove)
                        guard var current = controller.todos.first(where: { $0.id == todo.id }) else { return }
                        current.due = nil
                        controller.update(current)
                        dismiss()
                    }
                }
            }
        }
        .contentMargins(.top, 8, for: .scrollContent)
        .presentationDetents(calendarOpen ? [.large] : [.height(todo.due == nil ? 400 : 460)])
        .tint(.orange)
        .onChange(of: date) { _, newDate in
            guard var current = controller.todos.first(where: { $0.id == todo.id }) else { return }
            current.due = newDate
            controller.update(current)
        }
    }
}

/// "Date" and "Time" rows. The date opens a calendar under it: the system's compact date picker would do that
/// by itself, but switches from "Jan 2, 2027" to "1/28/27" once another day is picked. The time is the system's
/// compact picker, in 5-minute steps.
struct DeadlineDateTimeRows: View {
    @Binding var date: Date
    /// Whether the calendar is open, for a sheet that has to grow for it.
    var calendarOpen: Binding<Bool>? = nil
    @State private var showCalendar = false

    var body: some View {
        let text = date.formatted(date: .abbreviated, time: .omitted)
        HStack {
            Text("Date")
            Spacer()
            Button {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                withAnimation(.snappy) {
                    showCalendar.toggle()
                    calendarOpen?.wrappedValue = showCalendar
                }
            } label: {
                Text(text)
                    .lineLimit(1)
                    .foregroundStyle(showCalendar ? Color.orange : Color.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Date")
            .accessibilityValue(text)
            .accessibilityHint(showCalendar ? "Closes the calendar" : "Opens the calendar")
        }
        if showCalendar {
            DatePicker("Date", selection: $date, in: Calendar.current.startOfDay(for: min(date, .now))..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(.orange)
                .onChange(of: Calendar.current.startOfDay(for: date)) { Analytics.tap(.deadlineDate) }
        }
        HStack {
            Text("Time")
            Spacer()
            IntervalDatePicker(selection: $date, mode: .time, style: .compact, minuteInterval: 5, event: .deadlineTime)
        }
        .id(Self.timeRow)
    }

    static let timeRow = "deadline-time"
}

extension View {
    /// Brings the whole calendar into view when it opens: its last week would be under the button at the bottom.
    func scrollsToCalendar(_ open: Bool) -> some View {
        ScrollViewReader { proxy in
            onChange(of: open) { _, isOpen in
                guard isOpen else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(400)) // once the keyboard is gone and the calendar is in
                    withAnimation(.snappy) { proxy.scrollTo(DeadlineDateTimeRows.timeRow, anchor: .bottom) }
                }
            }
        }
    }
}

/// The quick times from To-Do settings (8 AM · 2 PM · 9 PM by default): one tap sets the deadline's time.
struct TimeOfDayChips: View {
    @Binding var date: Date
    @AppStorage(AppSettings.todoQuickTimesKey, store: AppSettings.store) private var stored = ""

    var body: some View {
        let options = AppSettings.parseQuickTimes(stored).map(QuickTime.init(minutes:))
        let selected = QuickTime.matching(date, in: options)
        HStack(spacing: 6) {
            ForEach(options) { option in
                let isSelected = option == selected
                Button {
                    Analytics.tap(.deadlineQuickTime)
                    date = option.apply(to: date)
                } label: {
                    Text(option.label)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? Color.orange : Color(.tertiarySystemFill))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TimeFormat.string(hour: option.hour, minute: option.minute))
            }
        }
        .sensoryFeedback(.selection, trigger: date)
    }
}
