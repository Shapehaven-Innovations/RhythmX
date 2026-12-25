import XCTest

/// End-to-end smoke tests that drive the real app in-process, so they run the same on every iOS version
/// the app supports. Each test starts from a fresh install state (erase the simulator between runs).
final class RhythmXUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Skip onboarding; everything else is the app's normal first-run state.
        app.launchArguments += ["-didFinishOnboarding", "YES"]
        app.launch()
        // The first launch on a cold simulator can take over a minute to reach Today.
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90), "app did not reach the foreground")
    }

    private func element(labelContains text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// The splash covers the first screen for a few seconds but is hidden from accessibility, so a button under
    /// it is found while the splash still takes the tap. Taps again until `target` is there.
    private func tap(_ button: XCUIElement, until target: XCUIElement) -> Bool {
        for _ in 0..<5 {
            if button.exists { button.tap() }
            if target.waitForExistence(timeout: 4) { return true }
        }
        return false
    }

    func testTodayLaunches() {
        let today = app.tabBars.buttons["Today"]
        XCTAssertTrue(today.waitForExistence(timeout: 90), "app did not load")
        // The app restores the last selected tab, and the splash can take the first taps.
        for _ in 0..<5 where !today.isSelected {
            today.tap()
            _ = XCTWaiter.wait(for: [expectation(for: NSPredicate(format: "isSelected == YES"), evaluatedWith: today)], timeout: 4)
        }
        XCTAssertTrue(today.isSelected)
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 30), "Today did not load")
    }

    func testEveryTabOpens() {
        XCTAssertTrue(app.staticTexts["My daily insights"].waitForExistence(timeout: 90))
        for name in ["Calendar", "Tags", "Cycles", "Settings"] {
            let tab = app.tabBars.buttons[name]
            XCTAssertTrue(tab.waitForExistence(timeout: 10), "\(name) tab missing")
            tab.tap()
            XCTAssertTrue(tab.isSelected, "\(name) tab did not become selected")
        }
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts["My daily insights"].waitForExistence(timeout: 10))
    }

    func testSettingsShowsPrivacyCard() {
        let tab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 90))
        tab.tap()
        let card = element(labelContains: "Private by design")
        _ = card.waitForExistence(timeout: 30)
        var swipes = 0
        while !card.exists && swipes < 10 {
            if swipes % 2 == 0 { app.swipeUp() } else { app.swipeDown() }
            swipes += 1
        }
        XCTAssertTrue(card.waitForExistence(timeout: 10), "Private by design card not found in Settings")
    }

    func testLogPeriodStartsACycleThenTagSheetOpens() {
        let logPeriod = app.buttons["Log Period"]
        XCTAssertTrue(logPeriod.waitForExistence(timeout: 90), "Log Period button missing")
        XCTAssertTrue(element(labelContains: "No active cycle").exists, "expected a fresh install with no cycle")

        XCTAssertTrue(tap(logPeriod, until: app.staticTexts["When did it start?"]), "Log Period sheet did not open")
        let start = app.buttons["Start a new cycle"]
        XCTAssertTrue(start.exists)
        start.tap()

        XCTAssertTrue(app.staticTexts["When did it start?"].waitForNonExistence(timeout: 15), "sheet did not close")
        let noCycle = element(labelContains: "No active cycle")
        XCTAssertTrue(noCycle.waitForNonExistence(timeout: 15), "cycle was not started")

        // With a cycle running, the tag sheet opens from the Today card.
        let tag = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Log a tag'")).firstMatch
        XCTAssertTrue(tag.waitForExistence(timeout: 15), "Log a tag card missing")
        tag.tap()
        XCTAssertTrue(app.staticTexts["Add Tags"].waitForExistence(timeout: 10), "Add Tags sheet did not open")
    }

    /// First run: Skip and the swipe stop at the mode question, a pick opens the way, the pick survives a
    /// relaunch, and Settings changes it.
    func testTheModeIsPickedInOnboardingAndChangedInSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-didFinishOnboarding", "NO"]
        app.launch()
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 90))
        let question = app.staticTexts["What brings you here?"]
        XCTAssertTrue(tap(skip, until: question), "Skip leads to the question")
        XCTAssertFalse(app.buttons["Skip"].exists)
        XCTAssertFalse(app.buttons["Continue"].isEnabled)
        question.swipeLeft()
        XCTAssertFalse(app.staticTexts["When did your last period start?"].waitForExistence(timeout: 2))
        XCTAssertTrue(question.exists)

        modeRow("Planning", in: app).tap()
        XCTAssertTrue(app.buttons["Continue"].isEnabled)
        question.swipeLeft()   // the same swipe goes on once a mode is picked
        XCTAssertTrue(app.staticTexts["When did your last period start?"].waitForExistence(timeout: 10))
        app.terminate()

        app.launchArguments = ["-didFinishOnboarding", "YES"]
        app.launch()
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 90))
        settings.tap()
        XCTAssertTrue(modeRow("Planning", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(modeRow("Planning", in: app).isSelected, "the pick survives a relaunch")
        modeRow("Menopause", in: app).tap()
        XCTAssertTrue(modeRow("Menopause", in: app).isSelected)
        XCTAssertFalse(modeRow("Planning", in: app).isSelected)
        modeRow("Cycle", in: app).tap()
        XCTAssertTrue(modeRow("Cycle", in: app).isSelected)
    }

    private func modeRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }
}
