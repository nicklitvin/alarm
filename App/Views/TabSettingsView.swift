import SwiftUI
import WidgetKit

/// Settings for one tab (mostly when to notify), plus About & Updates.
struct TabSettingsView: View {
    let tab: AppTab

    var body: some View {
        NavigationStack {
            Form {
                switch tab {
                case .alarms: AlarmSettingsSection()
                case .timers: TimerSettingsSection()
                case .todos: TodoSettingsSection()
                case .notes: NotesSettingsSection()
                case .calculator: EmptyView() // nothing to set or delete
                }

                if tab != .calculator {
                    DeleteAllSection(tab: tab)
                }

                // The same setting on every tab; it changes the whole app.
                AppearanceSection()

                #if targetEnvironment(macCatalyst)
                MacLauncherSection()
                #else
                RemoveAdsSection() // the Mac app has no ads
                #endif

                Section {
                    NavigationLink {
                        AboutView()
                            .countsOpening(.settingsAbout)
                    } label: {
                        HStack {
                            Label("About & Updates", systemImage: "info.circle")
                            Spacer()
                            if UpdateChecker.shared.updateAvailable {
                                Text("Update")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.red))
                            } else {
                                Text("Version \(UpdateChecker.shared.installedVersionString)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            // No Done button: swipe the sheet down to close it.
        }
        .tint(.orange)
    }

    private var title: String {
        switch tab {
        case .alarms: "Alarm Settings"
        case .timers: "Timer Settings"
        case .todos: "To-Do Settings"
        case .notes: "Notes Settings"
        case .calculator: "Calculator Settings"
        }
    }
}

// MARK: - Appearance

/// Light or Dark for the whole app, or follow the iPhone (Mac) setting.
private struct AppearanceSection: View {
    @AppStorage(AppSettings.appearanceKey, store: AppSettings.store) private var appearance = AppAppearance.system.rawValue

    var body: some View {
        Section {
            Picker("Appearance", selection: $appearance.counting(.settingsAppearance)) {
                ForEach(AppAppearance.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            Text("Appearance")
        } footer: {
            Text(appearance == AppAppearance.system.rawValue
                 ? "Follows your device's Light or Dark setting. Applies to the whole app."
                 : "Always \(AppAppearance(rawValue: appearance)?.title ?? ""), whatever your device uses. Applies to the whole app.")
        }
    }
}

// MARK: - Delete all

/// "Delete All Alarms / Timers / To-Dos / Notes", with a confirmation.
private struct DeleteAllSection: View {
    let tab: AppTab
    @State private var confirming = false

    var body: some View {
        Section {
            Button(role: .destructive) {
                if let event = tab.deleteAllEvent { Analytics.tap(event) }
                if count > 0 { confirming = true }
            } label: {
                Label(title, systemImage: "trash")
            }
            .foregroundStyle(.red) // same red on every tab, even when there's nothing to delete
        } footer: {
            Text(footer)
        }
        .alert(question, isPresented: $confirming) {
            Button("Delete All", role: .destructive, action: deleteAll)
            Button("Cancel", role: .cancel) { Analytics.tap(.alertCancel) }
        } message: {
            Text(tab == .notes ? "They stay in Recently Deleted for 30 days." : "This can't be undone.")
        }
    }

    private var count: Int {
        switch tab {
        case .alarms: AlarmController.shared.alarms.count
        case .timers: TimerController.shared.timers.count + TimerController.shared.recents.count
            + (StopwatchController.shared.stopwatch.isReset ? 0 : 1)
        case .todos: TodoController.shared.todos.count
        case .notes: NotesController.shared.activeNotes.count
        case .calculator: 0
        }
    }

    private var title: String {
        switch tab {
        case .alarms: "Delete All Alarms"
        case .timers: "Delete All Timers"
        case .todos: "Delete All To-Dos"
        case .notes: "Delete All Notes"
        case .calculator: ""
        }
    }

    private var question: String {
        switch tab {
        case .alarms: "Delete all \(count) alarm\(count == 1 ? "" : "s")?"
        case .timers: "Cancel running timers and clear recent times?"
        case .todos: "Delete all \(count) to-do\(count == 1 ? "" : "s"), including completed ones?"
        case .notes: "Delete all \(count) note\(count == 1 ? "" : "s")?"
        case .calculator: ""
        }
    }

    private var footer: String {
        switch tab {
        case .timers: "Cancels any running timers, resets the stopwatch and clears your recent times."
        case .notes: "Moves every note to Recently Deleted, where you can recover them for 30 days."
        default: "Removes everything on this tab."
        }
    }

    private func deleteAll() {
        Analytics.tap(.settingsConfirmDeleteAll)
        switch tab {
        case .alarms: AlarmController.shared.deleteAll()
        case .timers:
            TimerController.shared.deleteAll()
            StopwatchController.shared.reset()
        case .todos: TodoController.shared.deleteAll()
        case .notes: NotesController.shared.deleteAll()
        case .calculator: break
        }
    }
}

// MARK: - Alarms

private struct AlarmSettingsSection: View {
    @AppStorage(AppSettings.alarmHeadsUpEnabledKey, store: AppSettings.store) private var headsUpEnabled = true
    @AppStorage(AppSettings.alarmHeadsUpMinutesKey, store: AppSettings.store) private var headsUpMinutes = 60
    @AppStorage(AppSettings.alarmWidgetHoursKey, store: AppSettings.store) private var widgetHours = 12
    @State private var pickingWidgetHours = false

    var body: some View {
        Section {
            Toggle("Heads-Up Notification", isOn: $headsUpEnabled.counting(.settingsHeadsUp))
            Picker("Notify Me", selection: $headsUpMinutes.counting(.settingsNotifyMe)) {
                ForEach(AppSettings.alarmHeadsUpChoices, id: \.self) { minutes in
                    Text("\(AppSettings.leadTimeName(minutes)) before").tag(minutes)
                }
            }
            .disabled(!headsUpEnabled)
        } header: {
            Text("Notifications")
        } footer: {
            Text(headsUpEnabled
                 ? "You'll get a notification \(AppSettings.leadTimeName(headsUpMinutes)) before each alarm, with a button to skip that ring."
                 : "No notification before alarms.")
        }
        .onChange(of: headsUpEnabled) { AlarmController.shared.refresh() }
        .onChange(of: headsUpMinutes) { AlarmController.shared.refresh() }

        Section {
            // Tap to scroll to any number of hours (1–24), right below.
            Button {
                Analytics.tap(.settingsWidgetHours)
                withAnimation(.snappy) { pickingWidgetHours.toggle() }
            } label: {
                LabeledContent("Show Alarm") {
                    Text(widgetHours == 1 ? "1 hour before" : "\(widgetHours) hours before")
                        .foregroundStyle(pickingWidgetHours ? Color.orange : Color.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if pickingWidgetHours {
                Picker("Hours Before", selection: $widgetHours) {
                    ForEach(Array(AppSettings.alarmWidgetHourRange), id: \.self) { hours in
                        Text(hours == 1 ? "1 hour" : "\(hours) hours").tag(hours)
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
            }
        } header: {
            Text("Widgets")
        } footer: {
            Text("When your next alarm appears in widgets and can be skipped.")
        }
        .onChange(of: widgetHours) {
            AlarmController.shared.refresh()
            WidgetCenter.shared.reloadAllTimelines()
        }

        WidgetToggles(rows: [
            ("Show Alarms", AppSettings.widgetShowsAlarmsKey, .settingsWidgetAlarms),
        ], footer: "Whether alarms appear in the Up Next widget.")
    }
}

/// "Widget" section: what the Up Next widget includes.
private struct WidgetToggles: View {
    let rows: [(title: String, key: String, event: AnalyticsEvent)]
    let footer: String

    var body: some View {
        Section {
            ForEach(rows, id: \.key) { row in
                WidgetToggleRow(title: row.title, key: row.key, event: row.event)
            }
        } header: {
            Text("Up Next Widget")
        } footer: {
            Text(footer)
        }
    }
}

private struct WidgetToggleRow: View {
    let title: String
    let event: AnalyticsEvent
    @AppStorage private var isOn: Bool

    init(title: String, key: String, event: AnalyticsEvent) {
        self.title = title
        self.event = event
        _isOn = AppStorage(wrappedValue: true, key, store: AppSettings.store)
    }

    var body: some View {
        Toggle(title, isOn: $isOn.counting(event))
            .onChange(of: isOn) { WidgetCenter.shared.reloadAllTimelines() }
    }
}

// MARK: - Timers

/// Timers have no settings of their own (just Delete All and About below).
/// The three one-tap times in New Timer, or "Use Recent Times" to show your last three instead.
/// Tap a time to set it with hour and minute wheels, right below (no extra pop-up).
private struct TimerSettingsSection: View {
    @AppStorage(AppSettings.timerQuickTimesKey, store: AppSettings.store) private var stored = ""
    @AppStorage(AppSettings.timerUsesRecentTimesKey, store: AppSettings.store) private var useRecent = false
    /// The quick time being changed with the wheels.
    @State private var editing: Int?

    private var times: [Int] { AppSettings.parseTimerQuickTimes(stored) }

    var body: some View {
        // One switch: your quick times when on, your last three times when off.
        Section {
            Toggle("Use Quick Times", isOn: Binding(get: { !useRecent }, set: { on in
                Analytics.tap(.settingsUseQuickTimes)
                withAnimation { useRecent = !on }
            }))
            if !useRecent {
                HStack(spacing: 8) {
                    ForEach(Array(times.enumerated()), id: \.offset) { index, seconds in
                        let selected = editing == index
                        Button {
                            Analytics.tap(.settingsTimerQuickTime)
                            withAnimation(.snappy) { editing = selected ? nil : index }
                        } label: {
                            Text(TimeFormat.compactDuration(TimeInterval(seconds)))
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize()
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Color.orange : Color(.tertiarySystemFill)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)

                if let index = editing, index < times.count {
                    DurationWheel(hours: component(index, unit: 3600, max: 24),
                                  minutes: component(index, unit: 60, max: 60),
                                  seconds: .constant(0), showsSeconds: false)
                        .transition(.opacity)
                }
            }
        } header: {
            Text("New Timer")
        } footer: {
            Text("Three one-tap times in New Timer. Tap one to change it with the wheels. When off, New Timer shows the last three times you used instead.")
        }
    }

    /// The hours or minutes of quick time `index`, for a wheel. Never lets a time become zero.
    private func component(_ index: Int, unit: Int, max: Int) -> Binding<Int> {
        Binding(
            get: { (times[index] / unit) % max },
            set: { newValue in
                var list = times
                let current = list[index]
                let hours = unit == 3600 ? newValue : current / 3600
                let minutes = unit == 60 ? newValue : (current % 3600) / 60
                list[index] = Swift.max(60, hours * 3600 + minutes * 60)
                stored = list.map(String.init).joined(separator: ",")
            }
        )
    }
}

// MARK: - To-dos

private struct TodoSettingsSection: View {
    @AppStorage(AppSettings.todoDueAlertEnabledKey, store: AppSettings.store) private var dueAlert = true
    @AppStorage(AppSettings.todoEarlyReminderMinutesKey, store: AppSettings.store) private var earlyMinutes = 0
    @AppStorage(AppSettings.weeklyNudgeEnabledKey, store: AppSettings.store) private var weeklyNudge = true

    var body: some View {
        Section {
            Toggle("At the Deadline", isOn: $dueAlert.counting(.settingsTodoAtDeadline))
            Picker("Early Reminder", selection: $earlyMinutes.counting(.settingsTodoEarlyReminder)) {
                ForEach(AppSettings.todoEarlyReminderChoices, id: \.self) { minutes in
                    Text(minutes == 0 ? "None" : "\(AppSettings.leadTimeName(minutes)) before").tag(minutes)
                }
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text(footer)
        }
        .onChange(of: dueAlert) { TodoController.shared.refreshReminders() }
        .onChange(of: earlyMinutes) { TodoController.shared.refreshReminders() }

        Section {
            Toggle("Weekly Reminder", isOn: $weeklyNudge.counting(.settingsWeeklyReminder))
        } footer: {
            Text("Asks if you have anything new to add, only when you haven't opened the app in a week.")
        }
        .onChange(of: weeklyNudge) { WeeklyNudge.restart() }

        QuickTimesSection()

        WidgetToggles(rows: [
            ("To-Dos with a Deadline", AppSettings.widgetShowsTimedTodosKey, .settingsWidgetTimedTodos),
            ("To-Dos without a Deadline", AppSettings.widgetShowsUntimedTodosKey, .settingsWidgetUntimedTodos),
        ], footer: "Choose which to-dos appear in the Up Next widget.")
    }

    private var footer: String {
        switch (dueAlert, earlyMinutes) {
        case (false, 0): "No notifications for to-dos. Deadlines still show in the app and widget."
        case (true, 0): "You'll get a notification when a to-do is due."
        case (false, let m): "You'll get a reminder \(AppSettings.leadTimeName(m)) before each deadline."
        case (true, let m): "You'll get a reminder \(AppSettings.leadTimeName(m)) before each deadline, and another when it's due."
        }
    }
}

/// The three quick times shown under a deadline (8 AM, 2 PM and 9 PM by default), stretched
/// across the row like the timer quick times. Tap one to change it with a time wheel right
/// below (no extra pop-up).
private struct QuickTimesSection: View {
    @AppStorage(AppSettings.todoQuickTimesKey, store: AppSettings.store) private var stored = ""
    /// The quick time being changed with the wheel.
    @State private var editing: Int?

    private var times: [Int] { AppSettings.parseQuickTimes(stored) }

    var body: some View {
        Section {
            HStack(spacing: 8) {
                ForEach(Array(times.enumerated()), id: \.offset) { index, minutes in
                    let selected = editing == index
                    Button {
                        Analytics.tap(.settingsTodoQuickTime)
                        withAnimation(.snappy) { editing = selected ? nil : index }
                    } label: {
                        Text(QuickTime(minutes: minutes).label)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(selected ? Color.orange : Color(.tertiarySystemFill)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)

            if let index = editing, index < times.count {
                IntervalDatePicker(selection: time(at: index), mode: .time, style: .wheels, minuteInterval: 5)
                    .frame(maxWidth: .infinity)
                    .transition(.opacity)
            }
        } header: {
            Text("Quick Times")
        } footer: {
            Text("One-tap times under a to-do's deadline. Tap one to change it.")
        }
    }

    /// Quick time `index` as a date for the wheel. After a change the list re-sorts, so the
    /// wheel keeps following the time it's changing.
    private func time(at index: Int) -> Binding<Date> {
        Binding(
            get: {
                let minutes = times[index]
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                let value = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                var list = times
                list[index] = value
                let sorted = AppSettings.parseQuickTimes(AppSettings.formatQuickTimes(list))
                stored = AppSettings.formatQuickTimes(sorted)
                editing = sorted.firstIndex(of: value) ?? index
            }
        )
    }
}

// MARK: - Notes

private struct NotesSettingsSection: View {
    @State private var notes = NotesController.shared
    @State private var showRecentlyDeleted = false

    var body: some View {
        Section {
            Picker("Sort By", selection: Binding(get: { notes.sort }, set: {
                Analytics.tap(.settingsNotesSort)
                notes.setSort($0)
            })) {
                ForEach(NotesSort.allCases) { sort in
                    Text(sort.name).tag(sort)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Sort By")
        } footer: {
            Text("Pinned notes always stay on top.")
        }

        // Deleted notes wait here for 30 days. Opens as its own sheet (swipe down to close).
        Section {
            Button {
                Analytics.tap(.settingsRecentlyDeleted)
                showRecentlyDeleted = true
            } label: {
                HStack {
                    Label("Recently Deleted", systemImage: "trash")
                        .foregroundStyle(.primary)
                    Spacer()
                    if !notes.deletedNotes.isEmpty {
                        Text("\(notes.deletedNotes.count)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .sheet(isPresented: $showRecentlyDeleted) {
                NavigationStack { RecentlyDeletedView() }
            }
        } footer: {
            Text("Deleted notes can be recovered for 30 days.")
        }
    }
}

#if targetEnvironment(macCatalyst)
// MARK: - Mac

/// Mac: the floating quick launcher. In every tab's settings, since it isn't about one tab.
private struct MacLauncherSection: View {
    @AppStorage(AppSettings.macShowsLauncherKey, store: AppSettings.store) private var showsLauncher = false

    var body: some View {
        Section {
            Toggle("Show Quick Launcher", isOn: $showsLauncher.counting(.settingsMacLauncher))
        } header: {
            Text("Mac")
        } footer: {
            Text("A small X that floats above all your windows. Drag it anywhere; click an arm to open Alarms, Timers, To-Do or Notes, or click the middle to give it a spin.")
        }
        .onChange(of: showsLauncher) { MenuBarBridge.update() }
    }
}
#endif
