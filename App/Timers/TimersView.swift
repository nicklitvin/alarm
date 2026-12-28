import SwiftUI

/// The stopwatch and running timers. New timers are set up in a sheet (like adding an alarm);
/// Stopwatch starts one right away.
struct TimersView: View {
    @Environment(TimerController.self) private var controller
    @State private var stopwatch = StopwatchController.shared
    @State private var showNew = false
    @State private var errorMessage: String?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        NavigationStack {
            Group {
                // iPad and the Mac: the stopwatch in its own column, timers as a grid of cards.
                if horizontalSizeClass == .regular { grid } else { list }
            }
            .background(Color(.systemGroupedBackground))
            .overlay {
                if controller.timers.isEmpty && stopwatch.stopwatch.isReset {
                    ContentUnavailableView("No Timers Yet", systemImage: "timer")
                }
            }
            .navigationTitle("Timers")
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                // The stopwatch shares the pill with the settings button.
                TabHeader(title: "Timers", tab: .timers, actions: [
                    TabHeaderAction(systemImage: "stopwatch", label: "Start Stopwatch",
                                    isDisabled: !stopwatch.stopwatch.isReset) {
                        Analytics.tap(.stopwatchStart)
                        stopwatch.start()
                    },
                ]) { _ in
                    let running = controller.timers.filter { $0.state != .paused }.count
                    let paused = controller.timers.count - running
                    switch (running, paused) {
                    case (0, 0): return nil
                    case (_, 0): return "\(running) running"
                    case (0, _): return "\(paused) paused"
                    default: return "\(running) running · \(paused) paused"
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                AdSlot(tab: .timers) {
                    BottomActionButton(title: "New Timer", systemImage: "plus") {
                        Analytics.tap(.timerNew)
                        showNew = true
                    }
                }
            }
            .animation(.default, value: controller.timers)
            .onChange(of: AppNavigation.shared.linkOpenCount) {
                if !AppNavigation.shared.pendingNewTimer { showNew = false }
            }
            .task(id: AppNavigation.shared.pendingNewTimer) {
                // The widget's timer button: New Timer, ready to pick a time.
                guard AppNavigation.shared.pendingNewTimer else { return }
                AppNavigation.shared.pendingNewTimer = false
                showNew = true
            }
            .sheet(isPresented: $showNew) {
                NewTimerSheet(recentTimes: controller.newTimerChoices, title: AppSettings.timerUsesRecentTimes ? "Recent" : "Quick Times") { duration, label in start(duration, label: label) }
            }
            .alert("Couldn't Start Timer", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { Analytics.tap(.alertOK) }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .tint(.orange)
    }

    private var list: some View {
        List {
            if !stopwatch.stopwatch.isReset {
                Section("Stopwatch") {
                    // One row, laps included, so swiping moves the whole stopwatch.
                    VStack(spacing: 0) {
                        StopwatchRow(controller: stopwatch)
                        ForEach(stopwatch.stopwatch.lapSplits(), id: \.number) { lap in
                            Divider()
                            HStack {
                                Text("Lap \(lap.number)")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(Stopwatch.format(lap.split))
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            .padding(.vertical, 10)
                        }
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            Analytics.tap(.stopwatchDelete)
                            stopwatch.reset()
                        }
                            .tint(.red)
                    }
                }
            }

            if !controller.timers.isEmpty {
                Section("Running") {
                    ForEach(controller.timers) { timer in
                        TimerRow(timer: timer)
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    Analytics.tap(.timerDelete)
                                    controller.cancel(timer.id)
                                }
                                    .tint(.red)
                            }
                    }
                }
            }

        }
        .listStyle(.insetGrouped)
        // Always the same light gray as the other tabs (an empty list would otherwise be white).
        .scrollContentBackground(.hidden)
    }

    /// The wide layout: a stopwatch card (with its laps) on the left while it's in use, and the
    /// timers as cards filling the rest. Long-press a card to cancel or reset.
    private var grid: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 16) {
                if !stopwatch.stopwatch.isReset {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Stopwatch")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        VStack(spacing: 0) {
                            StopwatchRow(controller: stopwatch)
                                .padding(.vertical, 6)
                            ForEach(stopwatch.stopwatch.lapSplits(), id: \.number) { lap in
                                Divider()
                                HStack {
                                    Text("Lap \(lap.number)").foregroundStyle(.secondary)
                                    Spacer()
                                    Text(Stopwatch.format(lap.split)).monospacedDigit()
                                }
                                .font(.subheadline)
                                .padding(.vertical, 8)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                            Analytics.tap(.stopwatchDelete)
                            stopwatch.reset()
                        }
                        }
                    }
                    .frame(width: 340)
                }
                if !controller.timers.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Running")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                            ForEach(controller.timers) { timer in
                                TimerRow(timer: timer)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .contextMenu {
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                    Analytics.tap(.timerDelete)
                                    controller.cancel(timer.id)
                                }
                                    }
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
    }

    private func start(_ duration: TimeInterval, label: String) {
        Task {
            do {
                try await controller.start(duration: duration, label: label)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - New timer sheet

private struct NewTimerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var hours = 0
    @State private var minutes = 5
    @State private var seconds = 0
    @State private var label = ""
    /// The quick times from Timer settings, or the last three times used.
    let recentTimes: [RecentTimer]
    /// "Quick Times" or "Recent".
    let title: String
    let onStart: (TimeInterval, String) -> Void

    private var pickedDuration: TimeInterval {
        TimeInterval(hours * 3600 + minutes * 60 + seconds)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DurationWheel(hours: $hours, minutes: $minutes, seconds: $seconds)
                }
                .listRowBackground(Color.clear)

                Section {
                    // Recent times, the same chips as the to-do quick times: tap one to set the wheels.
                    HStack(spacing: 8) {
                        ForEach(recentTimes) { recent in
                            let selected = TimeInterval(hours * 3600 + minutes * 60 + seconds) == recent.duration
                            Button {
                                Analytics.tap(.newTimerQuickTime)
                                set(recent)
                            } label: {
                                Text(TimeFormat.compactDuration(recent.duration))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                    .fixedSize()
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .foregroundStyle(selected ? Color.white : Color.primary)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? Color.orange : Color(.tertiarySystemFill)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(recent.title)
                        }
                    }
                    .padding(.vertical, 4)
                    .sensoryFeedback(.selection, trigger: hours * 3600 + minutes * 60 + seconds)

                    HStack {
                        Text("Label")
                        TextField("Timer", text: $label)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.secondary)
                            .submitLabel(.done)
                    }
                } header: {
                    Text(title)
                }
            }
            .navigationTitle("New Timer")
            .navigationBarTitleDisplayMode(.inline)
            // The same big bottom button as the tabs; swipe the sheet down to cancel.
            .safeAreaInset(edge: .bottom) {
                BottomActionButton(title: "Start", systemImage: "play.fill") { start(pickedDuration) }
                    .disabled(pickedDuration == 0)
            }
        }
        .tint(.orange)
    }

    private func set(_ recent: RecentTimer) {
        let total = Int(recent.duration)
        hours = total / 3600
        minutes = total % 3600 / 60
        seconds = total % 60
        if label.isEmpty || recentTimes.contains(where: { $0.label == label }) { label = recent.label }
    }

    private func start(_ duration: TimeInterval) {
        guard duration > 0 else { return }
        Analytics.tap(.newTimerStart)
        onStart(duration, label.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss()
    }
}

// MARK: - Stopwatch

/// The running (or paused) stopwatch: elapsed time to the hundredth, with Lap and Pause while
/// running, Reset and Resume while paused.
private struct StopwatchRow: View {
    let controller: StopwatchController

    var body: some View {
        let stopwatch = controller.stopwatch
        HStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 0.03, paused: !stopwatch.isRunning)) { context in
                Text(Stopwatch.format(stopwatch.elapsed(at: context.date)))
                    .font(.system(size: 34, weight: .light))
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            if stopwatch.isRunning {
                CircleButton(systemImage: "flag.fill") { Analytics.tap(.stopwatchLap); controller.lap() }
                    .accessibilityLabel("Lap")
                CircleButton(systemImage: "pause.fill") { Analytics.tap(.stopwatchPause); controller.pause() }
                    .accessibilityLabel("Pause")
            } else {
                CircleButton(systemImage: "arrow.counterclockwise") { Analytics.tap(.stopwatchReset); controller.reset() }
                    .accessibilityLabel("Reset")
                CircleButton(systemImage: "play.fill") { Analytics.tap(.stopwatchResume); controller.start() }
                    .accessibilityLabel("Resume")
            }
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.impact(weight: .light), trigger: stopwatch.laps.count)
    }
}

// MARK: - Running timer row

private struct TimerRow: View {
    @Environment(TimerController.self) private var controller
    let timer: TimerItem

    var body: some View {
        // Ticks aligned to the fire time so the seconds flip exactly on the beat.
        let anchor = timer.fireDate.addingTimeInterval(-(timer.duration.rounded(.up) + 1))
        TimelineView(.periodic(from: anchor, by: 1)) { context in
            let left = timer.timeLeft(at: context.date)
            HStack(spacing: 14) {
                ProgressRing(
                    progress: timer.duration > 0 ? left / timer.duration : 0,
                    systemImage: timer.state == .ringing ? "bell.fill" : nil
                )

                VStack(alignment: .leading, spacing: 0) {
                    Text(timer.state == .ringing ? "Time's up" : TimeFormat.clock(left - 0.05))
                        .font(.system(size: 34, weight: .light))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                    Text(timer.state == .paused ? "\(timer.title) · Paused" : timer.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                switch timer.state {
                case .ringing:
                    Button("Stop") { Analytics.tap(.timerStop); controller.cancel(timer.id) }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .tint(.red)
                case .running:
                    CircleButton(systemImage: "pause.fill") { Analytics.tap(.timerPause); controller.pause(timer.id) }
                case .paused:
                    CircleButton(systemImage: "play.fill") { Analytics.tap(.timerResume); controller.resume(timer.id) }
                }
            }
            .padding(.vertical, 4)
        }
    }
}

private struct ProgressRing: View {
    let progress: Double
    let systemImage: String?

    var body: some View {
        ZStack {
            Circle().stroke(Color.orange.opacity(0.18), lineWidth: 5)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(Color.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: progress)
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(.orange)
                    .symbolEffect(.pulse)
            }
        }
        .frame(width: 44, height: 44)
    }
}

private struct CircleButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.orange.opacity(0.15)))
                .foregroundStyle(.orange)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Hours / minutes / seconds wheels

/// Hour, minute (and second) wheels. Also used for the quick times in Timer settings.
struct DurationWheel: View {
    @Binding var hours: Int
    @Binding var minutes: Int
    @Binding var seconds: Int
    var showsSeconds = true

    /// Numbers end at the same spot in every column, and each label starts a fixed gap after it.
    private static let numberWidth: CGFloat = 40
    private static let labelWidth: CGFloat = 52
    private static let gap: CGFloat = 6

    var body: some View {
        HStack(spacing: 0) {
            wheel($hours, range: 0..<24, unit: "hours")
            wheel($minutes, range: 0..<60, unit: "min")
            if showsSeconds {
                wheel($seconds, range: 0..<60, unit: "sec")
            }
        }
        .frame(height: 180)
    }

    private func wheel(_ selection: Binding<Int>, range: Range<Int>, unit: String) -> some View {
        Picker(unit, selection: selection) {
            ForEach(range, id: \.self) { value in
                HStack(spacing: 0) {
                    Text("\(value)")
                        .monospacedDigit()
                        .frame(width: Self.numberWidth, alignment: .trailing)
                    Color.clear.frame(width: Self.gap + Self.labelWidth)
                }
                .tag(value)
            }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .clipped()
        .contentShape(Rectangle())
        .overlay {
            HStack(spacing: 0) {
                Color.clear.frame(width: Self.numberWidth + Self.gap)
                Text(unit)
                    .font(.headline)
                    .frame(width: Self.labelWidth, alignment: .leading)
            }
            .allowsHitTesting(false)
        }
    }
}
