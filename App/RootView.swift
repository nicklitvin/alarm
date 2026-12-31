import Observation
import SwiftUI
import UIKit
import WidgetKit

enum AppTab: Hashable {
    case alarms, timers, todos, notes, calculator
}

/// Which tab is showing, and which item to open. Notifications and widget links use it.
@MainActor
@Observable
final class AppNavigation {
    static let shared = AppNavigation()
    var tab: AppTab = .alarms
    /// Set to open that item's editor; the tab clears it once shown.
    var pendingAlarmID: UUID?
    var pendingTodoID: UUID?
    var pendingNoteID: UUID?
    /// Set to start a new note (Notes) or open New Timer (Timers); the tab clears it.
    var pendingNewNote = false
    var pendingNewTimer = false
    /// The page about Extra Tabs is up.
    var showsExtraTabs = false
    /// Goes up every time a link is opened (a widget tap, a notification, the menu bar). Open
    /// sheets (settings, editors) watch it and close, so the tab underneath shows.
    private(set) var linkOpenCount = 0

    /// The last link opened and when: the same link arrives twice on a cold launch (from the scene
    /// as it connects, then from SwiftUI's onOpenURL), and should only count once.
    @ObservationIgnored private var lastOpened: (url: URL, date: Date)?

    /// Opens a link (alarmapp://…, or a shared note's web link) unless the same one was just opened.
    func open(url: URL) {
        let isSharedNote = NoteShareLink.isShareLink(url)
        let link = DeepLink(url: url)
        guard isSharedNote || link != nil else { return }
        if let last = lastOpened, last.url == url, Date().timeIntervalSince(last.date) < 2 { return }
        lastOpened = (url, Date())
        if isSharedNote {
            open(.notes)
            guard Purchases.shared.hasExtraTabs else { return } // the web page shows the note too
            SharedNoteOpener.shared.open(url) // adds a copy, then opens it
        } else if let link {
            Analytics.tap(link.analyticsEvent)
            open(link)
        }
    }

    func open(_ link: DeepLink) {
        linkOpenCount += 1
        // Every other tab comes with Extra Tabs.
        guard Purchases.shared.hasExtraTabs || link.isAboutAlarms else {
            tab = .alarms
            showsExtraTabs = true
            return
        }
        showsExtraTabs = false
        switch link {
        case .alarms:
            tab = .alarms
        case .alarm(let id):
            tab = .alarms
            pendingAlarmID = id
        case .timers:
            tab = .timers
        case .todos:
            tab = .todos
        case .todo(let id):
            tab = .todos
            pendingTodoID = id
        case .notes:
            tab = .notes
        case .note(let id):
            tab = .notes
            pendingNoteID = id
        case .newNote:
            tab = .notes
            pendingNewNote = true
        case .newTimer:
            tab = .timers
            pendingNewTimer = true
        case .calculator:
            tab = .calculator
        }
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppSettings.appearanceKey, store: AppSettings.store) private var appearance = AppAppearance.system.rawValue
    @State private var navigation = AppNavigation.shared
    @State private var updates = UpdateChecker.shared
    @State private var purchases = Purchases.shared

    var body: some View {
        // Without Extra Tabs there's only Alarms, so no tab bar either. (A ZStack, so what's below stays put when they're bought.)
        ZStack {
            if purchases.hasExtraTabs { tabs } else { AlarmListView() }
        }
        .tint(.orange)
        .sheet(isPresented: $navigation.showsExtraTabs) { ExtraTabsView() }
        .onAppear(perform: MacWindow.configure)
        // Light or Dark from settings, for every window (sheets and alerts included).
        .onAppear { AppearanceStyle.apply(appearance) }
        .onChange(of: appearance) { _, value in AppearanceStyle.apply(value) }
        .sheet(item: $updates.updatePrompt) { release in
            UpdatePromptView(release: release)
        }
        .sheet(isPresented: Binding(
            get: { !updates.whatsNew.isEmpty },
            set: { if !$0 { updates.whatsNew = [] } }
        )) {
            WhatsNewView(releases: updates.whatsNew)
        }
        .reviewPrompt()
        .onOpenURL { url in
            // Taps on widgets: open exactly what was tapped. Other apps can open these links too.
            navigation.open(url: url)
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            // A shared note's web link.
            if let url = activity.webpageURL { navigation.open(url: url) }
        }
        .modifier(SharedNoteStatus())
        .task {
            guard !ScreenshotDemo.isActive else { return } // no sheets over the screenshots
            updates.showWhatsNewIfUpdated()
            updates.checkIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                WeeklyNudge.restart()
                Analytics.appBecameActive()
                TodoController.shared.reload()
                Task { await NotificationScheduler.removeDeliveredForRungAlarms() }
                if !ScreenshotDemo.isActive { updates.checkIfNeeded() }
            }
            if phase == .background {
                Analytics.appWentToBackground()
                Backups.backUpNow()
                WidgetCenter.shared.reloadAllTimelines() // widgets always match what you just did
            }
        }
    }

    private var tabs: some View {
        TabView(selection: Binding(get: { navigation.tab }, set: { tab in
            // Only taps on the bar come through here, not tabs opened by a link.
            Analytics.tap(tab.tabEvent)
            navigation.tab = tab
        })) {
            Tab("Alarms", systemImage: "alarm.fill", value: AppTab.alarms) {
                AlarmListView()
            }
            Tab("Timers", systemImage: "timer", value: AppTab.timers) {
                TimersView()
            }
            Tab("To-Do", systemImage: "checklist", value: AppTab.todos) {
                TodoListView()
            }
            Tab("Notes", systemImage: "note.text", value: AppTab.notes) {
                NotesListView()
            }
            Tab("Calculator", systemImage: "plus.forwardslash.minus", value: AppTab.calculator) {
                CalculatorView()
            }
        }
        // A tab bar on iPhone; a sidebar on iPad and the Mac, where there's room for one.
        .tabViewStyle(.sidebarAdaptable)
    }
}

/// The Mac app's window: big enough for the wide layouts (sidebar plus two columns), and the
/// iPhone-style title bar hidden since every tab draws its own header.
enum MacWindow {
    static func configure() {
        #if targetEnvironment(macCatalyst)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.sizeRestrictions?.minimumSize = CGSize(width: 820, height: 560)
            scene.titlebar?.titleVisibility = .hidden
            scene.titlebar?.toolbar = nil
        }
        #endif
    }
}

/// Applies the Appearance setting to all of the app's windows. Setting it on the window (not just
/// SwiftUI's preferred color scheme) covers sheets, alerts, menus and the Mac's extra windows,
/// and going back to System really follows the system again.
enum AppearanceStyle {
    @MainActor
    static func apply(_ rawValue: String) {
        let style: UIUserInterfaceStyle = switch AppAppearance(rawValue: rawValue) ?? .system {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}
