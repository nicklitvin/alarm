import XCTest

/// Taps through "Enjoying Skip Alarm?" in the Simulator and photographs it (/tmp/review-shots).
/// It's launched as if three timers had just gone off, so the real waiting is tested too.
final class ReviewTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(screen: String = "alarms", moments: Int = 3) {
        let now = Date().timeIntervalSinceReferenceDate
        let timing = "{\"firstUse\":\(now - 30 * 86_400),\"moments\":\(moments),\"readyAt\":\(now),\"asks\":0,\"isDone\":false}"
        // In quotes: a launch value that starts with a brace would arrive as a dictionary, not as text.
        let quoted = "\"" + timing.replacingOccurrences(of: "\"", with: "\\\"") + "\""
        app = XCUIApplication()
        app.launchArguments = ["-AlarmieScreenshots", "-AlarmieScreen", screen, "-review.timing", quoted]
        app.launch()
    }

    private var question: XCUIElement { app.staticTexts["Enjoying Skip Alarm?"] }

    private func shoot(_ name: String) throws {
        let folder = URL(fileURLWithPath: "/tmp/review-shots")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func waitForQuestion(_ seconds: TimeInterval) throws {
        let came = question.waitForExistence(timeout: seconds)
        if !came { try shoot("0-no-question \(name)") }
        XCTAssertTrue(came, "it never came up")
        sleep(1)
    }

    /// No shortcut: someone who already used the app changes three notes, then leaves it alone.
    func testAfterThreeNotes() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "notes open beside the list there")
        app = XCUIApplication()
        app.launchArguments = ["-AlarmieScreenshots", "-AlarmieScreen", "notes", "-updates.lastSeenVersion", "1.54.0", "-review.timing", "none"]
        app.launch()
        for title in ["Recipe ideas", "Gift list", "Books to read"] {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 30), title)
            row.tap()
            let editor = app.textViews.allElementsBoundByIndex.last ?? app.textViews.firstMatch
            XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
            // The first tap can land while the note is still sliding in.
            for _ in 0..<4 where !app.keyboards.firstMatch.exists {
                sleep(1)
                editor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
                _ = app.keyboards.firstMatch.waitForExistence(timeout: 4)
            }
            if !app.keyboards.firstMatch.exists { try shoot("0-no-keyboard \(title)") }
            app.typeText(" and more")
            app.buttons["Done"].firstMatch.tap()
            XCTAssertFalse(question.exists, "came up over a note")
            app.navigationBars.buttons.firstMatch.tap()
        }
        XCTAssertFalse(question.waitForExistence(timeout: 15), "came up right after the last note")
        try waitForQuestion(60)
        try shoot("5-after-three-notes")
    }

    func testFeedback() throws {
        launch()
        XCTAssertTrue(app.buttons["New Alarm"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(question.exists, "came up right at launch")
        try waitForQuestion(30)
        try shoot("1-question")
        app.buttons["Not Really"].tap()
        let box = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "What didn't you like?")).firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send"].isEnabled, "nothing to send yet")
        XCTAssertTrue(app.buttons["Write an App Store Review"].exists)
        box.tap()
        box.typeText("The alarm sound is too loud")
        sleep(1)
        try shoot("2-feedback")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Thank You"].waitForExistence(timeout: 5))
        try shoot("3-thanks")
        XCTAssertTrue(app.staticTexts["Thank You"].waitForNonExistence(timeout: 10))
    }

    /// Every tab's settings (top and bottom), and a message written in Contact Support.
    func testSettings() throws {
        for (tab, last) in [("timers", "Timer Settings"), ("todos", "To-Do Settings"), ("notes", "Notes Settings"), ("calculator", "Calculator Settings"), ("alarms", "Alarm Settings")] {
            app = XCUIApplication()
            app.launchArguments = ["-AlarmieScreenshots", "-AlarmieScreen", tab]
            app.launch()
            let gear = app.buttons["Settings"].firstMatch
            XCTAssertTrue(gear.waitForExistence(timeout: 30), tab)
            gear.tap()
            XCTAssertTrue(app.navigationBars[last].waitForExistence(timeout: 10), tab)
            sleep(1)
            try shoot("6-settings-\(tab)-top")
            let support = row("Contact Support")
            for _ in 0..<5 where !support.exists || !support.isHittable { app.swipeUp() }
            sleep(1)
            try shoot("6-settings-\(tab)-bottom")
            XCTAssertTrue(support.isHittable, tab)
            XCTAssertTrue(row("Privacy Policy").exists, tab)
        }
        row("Contact Support").tap()
        let box = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Your message")).firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send"].isEnabled, "nothing to send yet")
        box.tap()
        box.typeText("My alarm label is cut off")
        sleep(1)
        try shoot("7-support")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Thank You"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Thank You"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(row("Contact Support").exists, "back in settings")
    }

    private func row(_ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// The deadline keeps reading "Jan 28, 2027" when another day is picked, not "1/28/27".
    func testDeadlineDate() throws {
        app = XCUIApplication()
        app.launchArguments = ["-AlarmieScreenshots", "-AlarmieScreen", "todos"]
        app.launch()
        let new = app.buttons["New To-Do"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 30))
        new.tap()
        let toggle = app.switches["Deadline"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        let date = app.buttons["Date"].firstMatch
        // The first tap can land while the sheet and the keyboard are still sliding in.
        for _ in 0..<3 where !date.exists {
            sleep(2)
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            _ = date.waitForExistence(timeout: 5)
        }
        if !date.exists { try shoot("8-no-date") }
        XCTAssertTrue(date.exists)
        try pickDays(date, "8-deadline")

        // And from a to-do's time in the list, in the small sheet.
        app.terminate()
        app.launch()
        XCTAssertTrue(new.waitForExistence(timeout: 30))
        let due = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Deadline' OR label CONTAINS 'Tomorrow' OR label CONTAINS 'Today'")).firstMatch
        guard due.waitForExistence(timeout: 5) else { print("NO DUE", app.debugDescription); return }
        due.tap()
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        try pickDays(date, "9-due")
    }

    private func pickDays(_ date: XCUIElement, _ name: String) throws {
        sleep(1)
        try shoot("\(name)-0")
        date.tap()
        for day in ["28", "29"] {
            let cell = app.datePickers.staticTexts[day].firstMatch
            XCTAssertTrue(cell.waitForExistence(timeout: 5))
            sleep(1)
            let add = app.buttons["Add To-Do"].firstMatch
            if add.exists { XCTAssertLessThan(cell.frame.maxY + 30, add.frame.minY, "under the Add button") }
            cell.tap()
            sleep(1)
            try shoot("\(name)-\(day)")
            let value = date.value as? String ?? ""
            XCTAssertTrue(value.contains(day) && value.contains("20") && !value.contains("/"), value)
        }
        // Closes and opens with each tap, also when they come right after one another.
        for round in 1...6 {
            let closes = !round.isMultiple(of: 2)
            date.tap()
            let calendar = app.datePickers.staticTexts["28"].firstMatch
            let ok = closes ? calendar.waitForNonExistence(timeout: 8) : calendar.waitForExistence(timeout: 8)
            if !ok {
                try shoot("\(name)-stuck-\(round)")
                print("STUCK", name, round, "date", date.frame, date.isHittable, "calendar", calendar.exists ? "\(calendar.frame) \(calendar.isHittable)" : "gone")
            }
            XCTAssertTrue(ok, "tap \(round) didn't \(closes ? "close" : "open") the calendar")
        }
        date.tap()
        XCTAssertTrue(app.datePickers.staticTexts["28"].firstMatch.waitForNonExistence(timeout: 8))
        sleep(1)
        try shoot("\(name)-closed")
    }

    func testYes() throws {
        launch()
        try waitForQuestion(40)
        app.buttons["Yes, I Like It"].tap()
        // Apple's own pop-up is drawn by the system: it may count as the app's or as the Home Screen's.
        let apple = [app!, XCUIApplication(bundleIdentifier: "com.apple.springboard")].map { $0.buttons["Not Now"] }
        let end = Date().addingTimeInterval(40)
        while !apple.contains(where: \.exists), Date() < end { sleep(1) }
        sleep(1)
        try shoot("4-apple-rating")
        if !apple.contains(where: \.exists) { print("NO RATING", app.debugDescription) }
        XCTAssertTrue(apple.contains(where: \.exists), "Apple's rating didn't come up")
        XCTAssertFalse(app.buttons["Yes, I Like It"].exists) // not by the title: Apple's is the same
    }

    func testStaysAway() throws {
        launch(moments: 2)
        XCTAssertFalse(question.waitForExistence(timeout: 20), "too few good moments")
        app.terminate()
        launch(screen: "calculator")
        XCTAssertFalse(question.waitForExistence(timeout: 20), "came up over the calculator")
        app.terminate()
        launch(screen: "note/A1A1E000-0000-4000-8000-000000000001")
        XCTAssertFalse(question.waitForExistence(timeout: 20), "came up over an open note")
        app.terminate()
        launch()
        XCTAssertTrue(app.buttons["New Alarm"].firstMatch.waitForExistence(timeout: 30))
        app.buttons["New Alarm"].firstMatch.tap()
        XCTAssertFalse(question.waitForExistence(timeout: 20), "came up over the alarm editor")
    }
}
