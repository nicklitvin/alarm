import SwiftUI
import UIKit

enum EditorTarget: Identifiable {
    case new
    case edit(AlarmItem)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let alarm): alarm.id.uuidString
        }
    }
}

struct AlarmListView: View {
    @Environment(AlarmController.self) private var controller
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var editorTarget: EditorTarget?

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                content(now: context.date)
            }
            .navigationTitle("Alarms")
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(title: "Alarms", tab: .alarms) { now in
                    controller.nextFire(now: now).map { "Next in \(TimeFormat.countdown(from: now, to: $0.date))" }
                }
            }
            .safeAreaInset(edge: .bottom) {
                AdSlot(tab: .alarms) {
                    BottomActionButton(title: "New Alarm", systemImage: "plus") {
                        Analytics.tap(.alarmNew)
                        editorTarget = .new
                    }
                }
            }
            .task(id: AppNavigation.shared.pendingAlarmID) {
                // Opened from a chat event: show that alarm.
                guard let id = AppNavigation.shared.pendingAlarmID else { return }
                AppNavigation.shared.pendingAlarmID = nil
                if let alarm = controller.alarms.first(where: { $0.id == id }) {
                    editorTarget = .edit(alarm)
                }
            }
            // A widget tap or notification closes the editor (unless it opens one itself).
            .onChange(of: AppNavigation.shared.linkOpenCount) {
                if AppNavigation.shared.pendingAlarmID == nil { editorTarget = nil }
            }
            .sheet(item: $editorTarget) { target in
                AlarmEditorView(target: target)
            }
        }
        .tint(.orange)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { controller.refresh() }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if controller.alarms.isEmpty {
            ContentUnavailableView("No Alarms", systemImage: "alarm")
                // The same light gray as the other tabs (it was white).
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground))
        } else if verticalSizeClass == .compact || horizontalSizeClass == .regular {
            // iPhone sideways, iPad and the Mac: a grid of cards that uses the width.
            landscape(now: now)
        } else {
            List {
                if !controller.isAuthorized {
                    Section { PermissionBanner() }
                }
                if !controller.notificationsAllowed {
                    Section {
                        PermissionBanner(
                            title: "Notifications Are Off",
                            message: "Turn on notifications for Skip Alarm in Settings to get the heads-up an hour before each alarm."
                        )
                    }
                }

                let soon = controller.soonAlarms(now: now), skipped = controller.skippedRings(now: now)
                if !soon.isEmpty || !skipped.isEmpty {
                    Section {
                        ForEach(skipped) { item in
                            SkippedAlarmCard(item: item, now: now)
                        }
                        ForEach(soon) { item in
                            SoonAlarmCard(item: item, now: now)
                        }
                    }
                }

                Section {
                    ForEach(controller.sortedAlarms) { alarm in
                        AlarmRow(alarm: alarm, now: now)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                Analytics.tap(.alarmOpen)
                                editorTarget = .edit(alarm)
                            }
                            // A red Delete, like the other tabs (onDelete picked up the orange tint).
                            .swipeActions(edge: .trailing) {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    Analytics.tap(.alarmDelete)
                                    controller.delete(alarm.id)
                                }
                                    .tint(.red)
                            }
                    }
                }
            }
            .listStyle(.insetGrouped)
            // The same light gray as the other tabs, empty space included.
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .animation(.default, value: controller.alarms)
        }
    }
}

// MARK: - Landscape

extension AlarmListView {
    /// Sideways (and on iPad and the Mac), a long list wastes the width. Instead: a grid of cards
    /// with big times, the dismiss card(s) across the top.
    fileprivate func landscape(now: Date) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if !controller.isAuthorized {
                    PermissionBanner()
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                ForEach(controller.skippedRings(now: now)) { item in
                    SkippedAlarmCard(item: item, now: now)
                        .padding(.horizontal, 14)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                ForEach(controller.soonAlarms(now: now)) { item in
                    SoonAlarmCard(item: item, now: now)
                        .padding(.horizontal, 14)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], spacing: 12) {
                    ForEach(controller.sortedAlarms) { alarm in
                        AlarmCard(alarm: alarm, now: now)
                            .onTapGesture {
                                Analytics.tap(.alarmOpen)
                                editorTarget = .edit(alarm)
                            }
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    Analytics.tap(.alarmDelete)
                                    controller.delete(alarm.id)
                                }
                            }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGroupedBackground))
        .animation(.default, value: controller.alarms)
    }
}

/// One alarm as a card (landscape): time, label and days, with its switch in the corner.
private struct AlarmCard: View {
    @Environment(AlarmController.self) private var controller
    let alarm: AlarmItem
    let now: Date

    var body: some View {
        let parts = TimeFormat.parts(hour: alarm.hour, minute: alarm.minute)
        VStack(alignment: .leading, spacing: 2) {
            // The time on the left with its switch right beside it.
            HStack(alignment: .center, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(parts.time)
                        .font(.system(size: 48, weight: .light))
                        .monospacedDigit()
                    if let period = parts.period {
                        Text(period).font(.title3)
                    }
                }
                .foregroundStyle(alarm.isEnabled ? .primary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Toggle("Enabled", isOn: Binding(
                    get: { alarm.isEnabled },
                    set: {
                        Analytics.tap(.alarmSwitch)
                        controller.setEnabled($0, for: alarm.id)
                    }
                ))
                .labelsHidden()
                .tint(.green)
                Spacer(minLength: 0)
            }
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(alarm.isEnabled ? Color.secondary : Color.secondary.opacity(0.7))
                .lineLimit(1)
            SkippedBadge(alarm: alarm, now: now)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// "Wake up · Weekdays".
    private var subtitle: String {
        let days = alarm.isRepeating ? alarm.repeatSummary
            : (alarm.isEnabled ? alarm.oneTimeDate.map { TimeFormat.dayDescription(for: $0, relativeTo: now) } ?? "Once" : "Once")
        let label = alarm.label.trimmingCharacters(in: .whitespaces)
        return label.isEmpty ? days : "\(alarm.title) · \(days)"
    }
}

// MARK: - Rows

private struct AlarmRow: View {
    @Environment(AlarmController.self) private var controller
    let alarm: AlarmItem
    let now: Date

    var body: some View {
        let parts = TimeFormat.parts(hour: alarm.hour, minute: alarm.minute)

        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(parts.time)
                        .font(.system(size: 52, weight: .light))
                        .monospacedDigit()
                    if let period = parts.period {
                        Text(period)
                            .font(.system(size: 24, weight: .regular))
                    }
                }
                .foregroundStyle(alarm.isEnabled ? .primary : .secondary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                SkippedBadge(alarm: alarm, now: now)
            }

            Spacer(minLength: 0)

            Toggle("Enabled", isOn: Binding(
                get: { alarm.isEnabled },
                set: {
                        Analytics.tap(.alarmSwitch)
                        controller.setEnabled($0, for: alarm.id)
                    }
            ))
            .labelsHidden()
            .tint(.green)
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        var parts: [String] = []
        if !alarm.label.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(alarm.title) }
        if alarm.isRepeating {
            parts.append(alarm.repeatSummary)
        } else if alarm.isEnabled, let date = alarm.oneTimeDate {
            parts.append(TimeFormat.dayDescription(for: date, relativeTo: now))
        } else if parts.isEmpty {
            parts.append("Alarm")
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Dismiss card

/// Shown for alarms that will ring within 12 hours, with a button to dismiss that ring.
private struct SoonAlarmCard: View {
    @Environment(AlarmController.self) private var controller
    let item: SoonAlarm
    let now: Date
    @State private var isWorking = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "alarm.waves.left.and.right.fill")
                .font(.title3)
                .foregroundStyle(.orange)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.orange.opacity(0.15)))
                .symbolEffect(.pulse)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.alarm.title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button {
                Analytics.tap(.alarmDismiss)
                isWorking = true
                Task {
                    await controller.dismissNextRing(of: item.alarm.id)
                    isWorking = false
                }
            } label: {
                Text("Skip").fontWeight(.semibold)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .disabled(isWorking)
        }
        .padding(.vertical, 6)
    }

    private var detail: String {
        "\(TimeFormat.string(for: item.date)) · in \(TimeFormat.countdown(from: now, to: item.date))"
    }
}

/// On an alarm whose next ring you skipped: "Skipped tomorrow".
private struct SkippedBadge: View {
    let alarm: AlarmItem
    let now: Date

    var body: some View {
        if let ring = alarm.skippedRing(at: now) {
            Text("Skipped \(SkippedAlarmCard.day(of: ring, now: now))")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.15), in: .capsule)
                .padding(.top, 4)
        }
    }
}

/// Takes the Skip card's place once you've skipped, with a button to take it back.
private struct SkippedAlarmCard: View {
    @Environment(AlarmController.self) private var controller
    let item: SoonAlarm
    let now: Date

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "zzz")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color(.tertiarySystemFill)))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.alarm.title)
                    .font(.headline)
                Text("Skipped \(Self.day(of: item.date, now: now)), \(TimeFormat.string(for: item.date))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button {
                Analytics.tap(.alarmUndoSkip)
                controller.undoSkip(of: item.alarm.id)
            } label: {
                Text("Undo").fontWeight(.semibold)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .padding(.vertical, 6)
    }

    /// "today", "tomorrow" or "Friday".
    static func day(of ring: Date, now: Date) -> String {
        let day = TimeFormat.dayDescription(for: ring, relativeTo: now)
        return ["Today", "Tomorrow"].contains(day) ? day.lowercased() : day
    }
}

// MARK: - Permission banner

private struct PermissionBanner: View {
    @Environment(\.openURL) private var openURL
    var title = "Alarms Are Off"
    var message = "Allow alarms in Settings so they can ring, even in Silent mode."
    /// Off when there's nothing to change in the Settings app.
    var showsSettingsButton = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if showsSettingsButton {
                Button("Open Settings") {
                    Analytics.tap(.openSystemSettings)
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.vertical, 4)
    }
}
