import SwiftUI

/// The title row at the top of every tab: big title on the left, a short status on the right
/// ("Next in 7h 12m", "2 running"), then the tab's settings button. Replaces the system navigation
/// bar on tab roots, so switching tabs doesn't animate (or flicker) toolbar buttons.
/// An extra button that shares the settings button's pill (e.g. Timers' stopwatch).
struct TabHeaderAction: Identifiable {
    let systemImage: String
    let label: String
    var isDisabled = false
    let action: () -> Void
    var id: String { label }
}

struct TabHeader<Accessory: View>: View {
    let title: String?
    let tab: AppTab
    let detail: ((Date) -> String?)?
    let background: Color
    /// Shown in one pill together with the settings button, like the buttons above a note.
    let actions: [TabHeaderAction]
    let accessory: () -> Accessory

    @State private var showSettings = false

    init(title: String?, tab: AppTab, detail: ((Date) -> String?)? = nil,
         background: Color = Color(.systemGroupedBackground), actions: [TabHeaderAction] = [],
         @ViewBuilder accessory: @escaping () -> Accessory) {
        self.title = title
        self.tab = tab
        self.detail = detail
        self.background = background
        self.actions = actions
        self.accessory = accessory
    }

    var body: some View {
        // Everything vertically centered, so the status text sits level with the gear.
        HStack(alignment: .center, spacing: 10) {
            if let title {
                Text(title)
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            if let detail {
                TimelineView(.everyMinute) { context in
                    if let text = detail(context.date) {
                        Text(text)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                    }
                }
            }
            accessory()
            if actions.isEmpty {
                SettingsButton { openSettings() }
            } else {
                // One Liquid Glass pill, like the buttons above a note.
                HStack(spacing: 0) {
                    ForEach(actions) { item in
                        Button(action: item.action) {
                            Image(systemName: item.systemImage)
                                .font(.system(size: HeaderButton.iconSize, weight: .medium))
                                .foregroundStyle(item.isDisabled ? Color.secondary : Color.orange)
                                .frame(width: HeaderButton.size, height: HeaderButton.size)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(item.isDisabled)
                        .accessibilityLabel(item.label)
                    }
                    SettingsButton(inPill: true) { openSettings() }
                }
                .padding(.horizontal, 2)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16) // room between the title and the content below
        .background(background)
        .sheet(isPresented: $showSettings) {
            TabSettingsView(tab: tab)
        }
        // A widget tap or notification closes settings, then shows its tab.
        .onChange(of: AppNavigation.shared.linkOpenCount) { showSettings = false }
    }

    private func openSettings() {
        Analytics.tap(tab.settingsEvent)
        showSettings = true
    }
}

/// The header buttons' size, the same everywhere (tabs, and the buttons above a note).
enum HeaderButton {
    static let iconSize: CGFloat = 21
    static let size: CGFloat = 48
}

extension TabHeader where Accessory == EmptyView {
    init(title: String?, tab: AppTab, background: Color = Color(.systemGroupedBackground),
         actions: [TabHeaderAction] = [], detail: ((Date) -> String?)? = nil) {
        self.init(title: title, tab: tab, detail: detail, background: background, actions: actions) { EmptyView() }
    }
}

/// Gear button with a dot when an app update is waiting. The dot is always in the view tree
/// (just transparent) so the button never changes shape.
struct SettingsButton: View {
    /// Inside a pill with other buttons: the pill draws the background.
    var inPill = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.system(size: HeaderButton.iconSize, weight: .medium))
                .foregroundStyle(.orange)
                .frame(width: HeaderButton.size, height: HeaderButton.size)
                .contentShape(Circle())
                // Liquid Glass, like the system's toolbar buttons (e.g. above a note).
                // .identity = no glass inside the pill (glassEffect has no isEnabled: in the Xcode 26.6 SDK).
                .glassEffect(inPill ? .identity : .regular.interactive(), in: .circle)
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 9, height: 9)
                        .opacity(UpdateChecker.shared.updateAvailable ? 1 : 0)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UpdateChecker.shared.updateAvailable ? "Settings, update available" : "Settings")
    }
}
