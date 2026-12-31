import SwiftUI
import WidgetKit

/// Settings for one tab (mostly when to notify), then what's the same on every tab: theme, your data,
/// purchases, and about. Each part has a heading, and each row an icon and a line that says what it does.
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
                case .calculator: EmptyView() // nothing to set
                }

                AppearanceSection()
                DataSection(tab: tab)

                #if targetEnvironment(macCatalyst)
                if Purchases.shared.hasExtraTabs { MacLauncherSection() } // it opens the other tabs
                #endif
                PurchasesSection()

                AboutSection()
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

/// A settings row: an icon, a title, and what it does (or how it's set) in small text below.
struct SettingsLabel: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    var isDestructive = false

    init(_ title: String, _ subtitle: String? = nil, systemImage: String, isDestructive: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.isDestructive = isDestructive
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(isDestructive ? Color.red : Color.orange)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(isDestructive ? Color.red : Color.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Theme

/// Light or Dark for the whole app, or follow the iPhone (Mac) setting.
private struct AppearanceSection: View {
    @AppStorage(AppSettings.appearanceKey, store: AppSettings.store) private var appearance = AppAppearance.system.rawValue

    var body: some View {
        Section("Appearance") {
            Picker(selection: $appearance.counting(.settingsAppearance)) {
                ForEach(AppAppearance.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            } label: {
                SettingsLabel("Theme", "For the whole app", systemImage: "circle.lefthalf.filled")
            }
            .pickerStyle(.menu)
        }
    }
}

// MARK: - About

private struct AboutSection: View {
    @Environment(\.openURL) private var openURL
    @State private var showSupport = false

    private static let privacyPage = URL(string: "https://\(NoteShareLink.host)/privacy.html")!

    var body: some View {
        Section("About") {
            NavigationLink {
                AboutView()
                    .countsOpening(.settingsAbout)
            } label: {
                HStack {
                    SettingsLabel("About & Updates", "Version \(UpdateChecker.shared.installedVersionString)", systemImage: "info.circle")
                    Spacer()
                    if UpdateChecker.shared.updateAvailable {
                        Text("Update")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.red))
                    }
                }
            }
            Button {
                Analytics.tap(.settingsPrivacy)
                openURL(Self.privacyPage)
            } label: {
                SettingsLabel("Privacy Policy", "What stays on your device, and what doesn't", systemImage: "hand.raised")
            }
            Button {
                Analytics.tap(.settingsSupport)
                showSupport = true
            } label: {
                SettingsLabel("Contact Support", "Report a problem or share an idea", systemImage: "envelope")
            }
            .sheet(isPresented: $showSupport) { ContactSupportView() }
        }
    }
}

// MARK: - Your data

/// Deleted notes, the backups of everything, and "Delete All" for this tab.
private struct DataSection: View {
    let tab: AppTab

    var body: some View {
        Section("Your Data") {
            if tab == .notes { RecentlyDeletedRow() }
            NavigationLink {
                BackupsView()
                    .countsOpening(.aboutBackups)
            } label: {
                SettingsLabel("Backups", "One for each of the last 14 days", systemImage: "clock.arrow.circlepath")
            }
            if tab != .calculator { DeleteAllRow(tab: tab) }
        }
    }
}

/// Deleted notes wait here for 30 days. Opens as its own sheet (swipe down to close).
private struct RecentlyDeletedRow: View {
    @State private var notes = NotesController.shared
    @State private var showRecentlyDeleted = false

    var body: some View {
        Button {
            Analytics.tap(.settingsRecentlyDeleted)
            showRecentlyDeleted = true
        } label: {
            HStack {
                SettingsLabel("Recently Deleted", "Deleted notes can be recovered for 30 days", systemImage: "arrow.uturn.backward")
                Spacer()
                if !notes.deletedNotes.isEmpty {
                    Text("\(notes.deletedNotes.count)")
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .sheet(isPresented: $showRecentlyDeleted) {
            NavigationStack { RecentlyDeletedView() }
        }
    }
}

/// "Delete All Alarms / Timers / To-Dos / Notes", with a confirmation.
private struct DeleteAllRow: View {
    let tab: AppTab
    @State private var confirming = false

    var body: some View {
        Button(role: .destructive) {
            if let event = tab.deleteAllEvent { Analytics.tap(event) }
            if count > 0 { confirming = true }
        } label: {
            // The same red on every tab, even when there's nothing to delete.
            SettingsLabel(title, subtitle, systemImage: "trash", isDestructive: true)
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

    private var subtitle: String {
        switch tab {
        case .timers: "Also resets the stopwatch and clears recent times"
        case .notes: "Moves every note to Recently Deleted"
        default: "Removes everything on this tab"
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
        Section("Notifications") {
            Toggle(isOn: $headsUpEnabled.counting(.settingsHeadsUp)) {
                SettingsLabel("Heads-Up Notification", "Before each alarm, with a button to skip it", systemImage: "bell")
            }
            Picker(selection: $headsUpMinutes.counting(.settingsNotifyMe)) {
                ForEach(AppSettings.alarmHeadsUpChoices, id: \.self) { minutes in
                    Text("\(AppSettings.leadTimeName(minutes)) before").tag(minutes)
                }
            } label: {
                SettingsLabel("Notify Me", systemImage: "clock")
            }
            .disabled(!headsUpEnabled)
        }
        .onChange(of: headsUpEnabled) { AlarmController.shared.refresh() }
        .onChange(of: headsUpMinutes) { AlarmController.shared.refresh() }

        Section("Widgets") {
            // Tap to scroll to any number of hours (1–24), right below.
            Button {
                Analytics.tap(.settingsWidgetHours)
                withAnimation(.snappy) { pickingWidgetHours.toggle() }
            } label: {
                // Not LabeledContent: it drops the value to a line of its own under a two-line label.
                HStack {
                    SettingsLabel("Show Alarm", "And let you skip it", systemImage: "alarm")
                    Spacer()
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
            if Purchases.shared.hasExtraTabs { // it's about Up Next
                WidgetToggleRow(title: "Show Alarms", systemImage: "square.grid.2x2", key: AppSettings.widgetShowsAlarmsKey, event: .settingsWidgetAlarms)
            }
        }
        .onChange(of: widgetHours) {
            AlarmController.shared.refresh()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

/// A switch for what the Up Next widget includes.
private struct WidgetToggleRow: View {
    let title: String
    let systemImage: String
    let event: AnalyticsEvent
    @AppStorage private var isOn: Bool

    init(title: String, systemImage: String, key: String, event: AnalyticsEvent) {
        self.title = title
        self.systemImage = systemImage
        self.event = event
        _isOn = AppStorage(wrappedValue: true, key, store: AppSettings.store)
    }

    var body: some View {
        Toggle(isOn: $isOn.counting(event)) {
            SettingsLabel(title, "In the Up Next widget", systemImage: systemImage)
        }
        .onChange(of: isOn) { WidgetCenter.shared.reloadAllTimelines() }
    }
}

// MARK: - Timers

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
        Section("New Timer") {
            Toggle(isOn: Binding(get: { !useRecent }, set: { on in
                Analytics.tap(.settingsUseQuickTimes)
                withAnimation { useRecent = !on }
            })) {
                SettingsLabel("Use Quick Times", useRecent ? "Off: shows the last three times you used" : "Three one-tap times. Tap one to change it",
                              systemImage: "timer")
            }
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
        Section("Notifications") {
            Toggle(isOn: $dueAlert.counting(.settingsTodoAtDeadline)) {
                SettingsLabel("At the Deadline", "When a to-do is due", systemImage: "bell")
            }
            Picker(selection: $earlyMinutes.counting(.settingsTodoEarlyReminder)) {
                ForEach(AppSettings.todoEarlyReminderChoices, id: \.self) { minutes in
                    Text(minutes == 0 ? "None" : "\(AppSettings.leadTimeName(minutes)) before").tag(minutes)
                }
            } label: {
                SettingsLabel("Early Reminder", "Before each deadline", systemImage: "clock")
            }
            Toggle(isOn: $weeklyNudge.counting(.settingsWeeklyReminder)) {
                SettingsLabel("Weekly Reminder", "Only if you haven't opened the app in a week", systemImage: "calendar")
            }
        }
        .onChange(of: dueAlert) { TodoController.shared.refreshReminders() }
        .onChange(of: earlyMinutes) { TodoController.shared.refreshReminders() }
        .onChange(of: weeklyNudge) { WeeklyNudge.restart() }

        QuickTimesSection()

        Section("Widgets") {
            WidgetToggleRow(title: "To-Dos with a Deadline", systemImage: "calendar.badge.clock", key: AppSettings.widgetShowsTimedTodosKey, event: .settingsWidgetTimedTodos)
            WidgetToggleRow(title: "To-Dos without a Deadline", systemImage: "checklist", key: AppSettings.widgetShowsUntimedTodosKey, event: .settingsWidgetUntimedTodos)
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
    }
}

#if targetEnvironment(macCatalyst)
// MARK: - Mac

/// Mac: the floating quick launcher. In every tab's settings, since it isn't about one tab.
private struct MacLauncherSection: View {
    @AppStorage(AppSettings.macShowsLauncherKey, store: AppSettings.store) private var showsLauncher = false

    var body: some View {
        Section {
            Toggle(isOn: $showsLauncher.counting(.settingsMacLauncher)) {
                SettingsLabel("Show Quick Launcher", "Floats above all your windows", systemImage: "macwindow")
            }
        } header: {
            Text("Mac")
        } footer: {
            Text("Drag the small X anywhere; click an arm to open Alarms, Timers, To-Do or Notes, or click the middle to give it a spin.")
        }
        .onChange(of: showsLauncher) { MenuBarBridge.update() }
    }
}
#endif
