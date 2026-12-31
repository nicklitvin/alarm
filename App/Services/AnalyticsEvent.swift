import Foundation

/// Every button Skip Alarm counts taps on. The name is all that is ever sent about a tap, and it
/// comes from this fixed list: there is deliberately no way to attach text, a label, a time or a
/// choice, so nothing you type or set can end up in the counts. The two exceptions aren't tap counts:
/// `feedbackSent` and `supportSent` carry the message someone wrote to us and sent (see `FeedbackText`).
///
/// Adding a button: add a case ("Screen: Button") and call `Analytics.tap(.yourCase)` in its action.
/// Renaming a case's text starts a new event in Mixpanel, so leave the existing ones alone.
enum AnalyticsEvent: String, CaseIterable, Sendable {
    // Tab bar
    case tabAlarms = "Tab: Alarms"
    case tabTimers = "Tab: Timers"
    case tabTodos = "Tab: To-Do"
    case tabNotes = "Tab: Notes"
    case tabCalculator = "Tab: Calculator"

    // Alarms
    case alarmsSettings = "Alarms: Settings"
    case alarmNew = "Alarms: New Alarm"
    case alarmOpen = "Alarms: Open Alarm"
    case alarmSwitch = "Alarms: On/Off Switch"
    case alarmDelete = "Alarms: Delete"
    case alarmDismiss = "Alarms: Dismiss Next Ring"
    case alarmUndoSkip = "Alarms: Undo Skip"

    // Add Alarm / Edit Alarm
    case alarmEditorAdd = "Alarm Editor: Add Alarm"
    case alarmEditorSave = "Alarm Editor: Save"
    case alarmEditorDelete = "Alarm Editor: Delete Alarm"
    case alarmEditorRepeatDay = "Alarm Editor: Repeat Day"
    case alarmEditorDeleteAfterRinging = "Alarm Editor: Delete After It Rings"
    case alarmEditorSound = "Alarm Editor: Sound"
    case alarmEditorPickSound = "Alarm Editor: Pick Sound"

    // Timers
    case timersSettings = "Timers: Settings"
    case timerNew = "Timers: New Timer"
    case timerPause = "Timers: Pause"
    case timerResume = "Timers: Resume"
    case timerStop = "Timers: Stop"
    case timerDelete = "Timers: Delete"
    case newTimerStart = "New Timer: Start"
    case newTimerQuickTime = "New Timer: Quick Time"
    case stopwatchStart = "Stopwatch: Start"
    case stopwatchLap = "Stopwatch: Lap"
    case stopwatchPause = "Stopwatch: Pause"
    case stopwatchResume = "Stopwatch: Resume"
    case stopwatchReset = "Stopwatch: Reset"
    case stopwatchDelete = "Stopwatch: Delete"

    // To-Do
    case todosSettings = "To-Do: Settings"
    case todoNew = "To-Do: New To-Do"
    case todoCheckbox = "To-Do: Checkbox"
    case todoSwipeDone = "To-Do: Swipe Done"
    case todoSwipeOneHour = "To-Do: Swipe 1 Hour"
    case todoSwipeTomorrow = "To-Do: Swipe Tomorrow"
    case todoDelete = "To-Do: Delete"
    case todoReorder = "To-Do: Reorder"
    case todoClearCompleted = "To-Do: Clear Completed"
    case todoOpenDeadline = "To-Do: Open Deadline"
    case todoCalendarButton = "To-Do: Calendar Button"
    case newTodoAdd = "New To-Do: Add To-Do"
    case newTodoDeadline = "New To-Do: Deadline Switch"
    case todoDetailsDeadline = "To-Do Details: Deadline Switch"
    case todoDetailsDelete = "To-Do Details: Delete"
    case todoDetailsDone = "To-Do Details: Done"
    case deadlineQuickTime = "Deadline: Quick Time"
    case deadlineDate = "Deadline: Change Date"
    case deadlineTime = "Deadline: Change Time"
    case deadlineOneHour = "Deadline: In 1 Hour"
    case deadlineTomorrow = "Deadline: Tomorrow"
    case deadlineRemove = "Deadline: Remove"

    // Notes
    case notesSettings = "Notes: Settings"
    case noteNew = "Notes: New Note"
    case noteOpen = "Notes: Open Note"
    case notePin = "Notes: Pin"
    case noteUnpin = "Notes: Unpin"
    case noteDelete = "Notes: Delete"
    case notesSearch = "Notes: Search Field"
    case notesSearchClear = "Notes: Clear Search"

    // Inside a note
    case editorVoiceStart = "Note Editor: Start Voice Input"
    case editorVoiceStop = "Note Editor: Stop Voice Input"
    case editorDone = "Note Editor: Done"
    case editorNumberedList = "Note Editor: Numbered List"
    case editorBulletedList = "Note Editor: Bulleted List"
    case editorChecklist = "Note Editor: Checklist"
    case editorSection = "Note Editor: Section"
    case editorCopySection = "Note Editor: Copy Section"
    case editorCheckbox = "Note Editor: Checkbox"
    case editorUndo = "Note Editor: Undo"
    case editorRedo = "Note Editor: Redo"
    case editorCopy = "Note Editor: Copy"
    case editorShareLink = "Note Editor: Share Link"
    case editorConfirmShareLink = "Note Editor: Confirm Share Link"
    case editorCut = "Note Editor: Cut"
    case editorClear = "Note Editor: Clear"
    case editorConfirmClear = "Note Editor: Confirm Clear"
    case editorDelete = "Note Editor: Delete"
    case editorConfirmDelete = "Note Editor: Confirm Delete"
    case editorCopyPicture = "Note Editor: Copy Picture"
    case editorDeletePicture = "Note Editor: Delete Picture"

    // Links in notes and to-dos (never which link)
    case linkOpen = "Link: Open"
    case linkCopy = "Link: Copy"
    case linkMake = "Link: Make Link"
    case linkRemove = "Link: Remove Link"

    // Recently Deleted
    case deletedOpenNote = "Recently Deleted: Open Note"
    case deletedRecover = "Recently Deleted: Recover"
    case deletedDelete = "Recently Deleted: Delete Permanently"
    case deletedRecoverAll = "Recently Deleted: Recover All"
    case deletedDeleteAll = "Recently Deleted: Delete All"
    case deletedConfirmDeleteAll = "Recently Deleted: Confirm Delete All"

    // Calculator (all digits count as one button, so no calculation can be pieced together)
    case calculatorSettings = "Calculator: Settings"
    case calculatorCopy = "Calculator: Copy Result"
    case calculatorNumber = "Calculator: Number Key"
    case calculatorDecimal = "Calculator: Decimal Point"
    case calculatorAdd = "Calculator: Plus"
    case calculatorSubtract = "Calculator: Minus"
    case calculatorMultiply = "Calculator: Times"
    case calculatorDivide = "Calculator: Divide"
    case calculatorEquals = "Calculator: Equals"
    case calculatorClear = "Calculator: Clear"
    case calculatorSign = "Calculator: Plus Minus"
    case calculatorPercent = "Calculator: Percent"
    case calculatorBackspace = "Calculator: Backspace"

    // Settings
    case settingsAppearance = "Settings: Appearance"
    case settingsHeadsUp = "Settings: Heads-Up Notification"
    case settingsNotifyMe = "Settings: Notify Me"
    case settingsWidgetHours = "Settings: Show Alarm Hours"
    case settingsWidgetAlarms = "Settings: Widget Shows Alarms"
    case settingsWidgetTimedTodos = "Settings: Widget Shows To-Dos with a Deadline"
    case settingsWidgetUntimedTodos = "Settings: Widget Shows To-Dos without a Deadline"
    case settingsUseQuickTimes = "Settings: Use Quick Times"
    case settingsTimerQuickTime = "Settings: Edit Timer Quick Time"
    case settingsTodoAtDeadline = "Settings: Notify at the Deadline"
    case settingsTodoEarlyReminder = "Settings: Early Reminder"
    case settingsWeeklyReminder = "Settings: Weekly Reminder"
    case settingsTodoQuickTime = "Settings: Edit To-Do Quick Time"
    case settingsNotesSort = "Settings: Sort Notes"
    case settingsRecentlyDeleted = "Settings: Recently Deleted"
    case settingsDeleteAllAlarms = "Settings: Delete All Alarms"
    case settingsDeleteAllTimers = "Settings: Delete All Timers"
    case settingsDeleteAllTodos = "Settings: Delete All To-Dos"
    case settingsDeleteAllNotes = "Settings: Delete All Notes"
    case settingsConfirmDeleteAll = "Settings: Confirm Delete All"
    case settingsMacLauncher = "Settings: Mac Quick Launcher"
    case settingsAbout = "Settings: About & Updates"
    case settingsPrivacy = "Settings: Privacy Policy"
    case settingsSupport = "Settings: Contact Support"

    // About, updates and backups
    case aboutCheckForUpdates = "About: Check for Updates"
    case aboutViewUpdate = "About: View Update"
    case aboutPatchNotes = "About: Patch Notes"
    case aboutBackups = "About: Backups"
    case backupOpen = "Backups: Pick Backup"
    case backupRestore = "Backups: Restore"
    case updateInAppStore = "Update: Update in App Store"
    case updateSkip = "Update: Skip This Version"
    case updateLater = "Update: Remind Me Later"
    case updateClose = "Update: Close"
    case whatsNewContinue = "What's New: Continue"

    // Ads and the no-ads upgrade
    case adTap = "Ad: Tap"
    case noAdsBuyFromAd = "Remove Ads: Button by Ad"
    case noAdsBuyFromSettings = "Remove Ads: Buy from Settings"
    case noAdsBuyFromPro = "Remove Ads: Buy from Pro Page"
    case noAdsRestore = "Remove Ads: Restore Purchase"
    case adPrivacyChoices = "Ads: Ad Privacy Choices"
    /// The one that isn't a button: the App Store confirmed the purchase.
    case noAdsPurchased = "Remove Ads: Purchased"

    // Pro
    case proStrip = "Pro: Line Below New Alarm"
    case proFromSettings = "Pro: Open from Settings"
    case proBuy = "Pro: Get Pro"
    /// Not a button: the App Store confirmed the purchase.
    case proPurchased = "Pro: Purchased"

    // "Enjoying Skip Alarm?"
    /// Not a button: the question came up.
    case reviewAsked = "Review: Asked"
    case reviewYes = "Review: Likes It"
    case reviewNo = "Review: Not Really"
    case reviewClose = "Review: Closed"
    case reviewAppStoreLink = "Review: App Store Link"
    case feedbackSent = "Review: Feedback Sent"
    case supportSent = "Support: Message Sent"

    // Pop-ups
    case alertCancel = "Alert: Cancel"
    case alertOK = "Alert: OK"
    case openSystemSettings = "Permission: Open Settings"

    // Outside the app
    case ringingStop = "Ringing Alarm: Stop"
    case notificationOpen = "Notification: Open"
    case notificationDismissAlarm = "Notification: Dismiss Alarm"
    case notificationTodoDone = "Notification: To-Do Done"
    case notificationTodoLater = "Notification: To-Do Remind Me Later"
    case notificationTodoTomorrow = "Notification: To-Do Tomorrow"
    case notificationExtendTimer = "Notification: Extend Timer"
    case liveActivityPause = "Live Activity: Pause Timer"
    case liveActivityResume = "Live Activity: Resume Timer"
    case liveActivityCancel = "Live Activity: Cancel Timer"
    case liveActivityExtend = "Live Activity: Extend Timer"
    case widgetDismissAlarm = "Widget: Dismiss Alarm"
    case widgetTodoCheckbox = "Widget: To-Do Checkbox"
    /// A widget, a Live Activity or the Mac's menu bar opened this tab.
    case shortcutAlarms = "Widget or Menu Bar: Open Alarms"
    case shortcutTimers = "Widget or Menu Bar: Open Timers"
    case shortcutTodos = "Widget or Menu Bar: Open To-Do"
    case shortcutNotes = "Widget or Menu Bar: Open Notes"
    case shortcutCalculator = "Widget or Menu Bar: Open Calculator"
}

extension CalculatorKey {
    /// Every digit is the same event: which number was pressed is not recorded.
    var analyticsEvent: AnalyticsEvent {
        switch self {
        case .digit: .calculatorNumber
        case .decimal: .calculatorDecimal
        case .op(.add): .calculatorAdd
        case .op(.subtract): .calculatorSubtract
        case .op(.multiply): .calculatorMultiply
        case .op(.divide): .calculatorDivide
        case .equals: .calculatorEquals
        case .clear: .calculatorClear
        case .sign: .calculatorSign
        case .percent: .calculatorPercent
        case .backspace: .calculatorBackspace
        }
    }
}

extension DeepLink {
    /// Only the tab, never which alarm, to-do or note.
    var analyticsEvent: AnalyticsEvent {
        switch self {
        case .alarms, .alarm: .shortcutAlarms
        case .timers, .newTimer: .shortcutTimers
        case .todos, .todo: .shortcutTodos
        case .notes, .note, .newNote: .shortcutNotes
        case .calculator: .shortcutCalculator
        }
    }
}

/// One counted tap, waiting to be sent.
struct AnalyticsTap: Codable, Equatable, Sendable {
    let name: String
    let time: Date
    /// Lets Mixpanel ignore a tap that arrives twice (sent again after a lost reply).
    let id: String
    /// Only for feedback someone wrote and sent.
    let feedback: String?

    init(_ event: AnalyticsEvent, time: Date = Date(), id: String = UUID().uuidString) {
        name = event.rawValue
        self.time = time
        self.id = id
        feedback = nil
    }

    init(feedback text: String, _ event: AnalyticsEvent = .feedbackSent, time: Date = Date(), id: String = UUID().uuidString) {
        name = event.rawValue
        self.time = time
        self.id = id
        feedback = FeedbackText.clean(text)
    }
}

/// What goes to Mixpanel. Foundation only, so `Tests/run.sh` can check exactly what is sent.
enum AnalyticsPayload {
    /// Mixpanel's track endpoint ignores events older than five days.
    static let maxAge: TimeInterval = 5 * 86_400 - 3_600
    /// Offline for long: only the newest taps are kept.
    static let maxWaiting = 1_000
    static let batchSize = 200

    static func stillUseful(_ taps: [AnalyticsTap], now: Date = Date()) -> [AnalyticsTap] {
        Array(taps.filter { now.timeIntervalSince($0.time) < maxAge }.suffix(maxWaiting))
    }

    /// `installID` is a random ID made on this device: it only tells installs apart.
    static func body(_ taps: [AnalyticsTap], token: String, installID: String, version: String, device: String) throws -> Data {
        let events: [[String: Any]] = taps.map { tap in
            var properties: [String: Any] = [
                "token": token,
                "time": Int(tap.time.timeIntervalSince1970),
                "distinct_id": installID,
                "$insert_id": tap.id,
                "app_version": version,
                "device": device,
            ]
            if let feedback = tap.feedback {
                for (name, piece) in FeedbackText.properties(feedback) { properties[name] = piece }
            }
            return ["event": tap.name, "properties": properties]
        }
        return try JSONSerialization.data(withJSONObject: events)
    }

    /// Whether to stop trying to send a batch: it arrived, or it was refused for good. False when
    /// trying again later can help (no connection, too many requests, a server problem).
    static func isSettled(status: Int?) -> Bool {
        guard let status else { return false }
        return status < 500 && status != 408 && status != 429
    }
}
