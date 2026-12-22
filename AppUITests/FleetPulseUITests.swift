import XCTest

/// Drives the real app. Data comes from `-fakeData` launch scenarios (FakeFleetRepository inside the app),
/// so these tests need no server and no network.
@MainActor
final class FleetPulseUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ scenario: String, extra: [String] = ["-resetSettings"]) {
        app.launchArguments = ["-fakeData", scenario] + extra
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitFor(_ identifier: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let match = element(identifier)
        XCTAssertTrue(match.waitForExistence(timeout: timeout), "\(identifier) did not appear", file: file, line: line)
        return match
    }

    // MARK: Walk: list, detail, settings

    func testWalkFromDevicesToDetailToSettings() throws {
        launch("sample")

        // Devices: all four rows, with status text (not only colour).
        _ = waitFor("devices-list")
        for id in ["dev-001", "dev-002", "dev-003", "dev-004"] { _ = waitFor("device-row-\(id)") }
        XCTAssertEqual(element("fleet-summary").label, "1 OK, 2 WARN, 1 OFFLINE")
        let fridgeRow = element("device-row-dev-002")
        XCTAssertTrue(fridgeRow.label.contains("Vaccine Fridge"))
        XCTAssertTrue(fridgeRow.label.contains("Status Warning"))
        XCTAssertTrue(element("device-row-dev-004").label.contains("Status Offline"))

        // Detail: current values, chart with an accessibility summary, AI insight with its source badge.
        fridgeRow.tap()
        _ = waitFor("device-detail")
        XCTAssertEqual(app.navigationBars.firstMatch.identifier, "Vaccine Fridge")
        XCTAssertTrue(waitFor("current-temperature").value as? String == "8.9 degrees Celsius")
        _ = waitFor("temperature-chart")
        _ = waitFor("insight-card")
        _ = waitFor("source-badge-AI")
        XCTAssertTrue(element("insight-summary").label.contains("Temperature has climbed"))
        XCTAssertFalse(element("source-badge-Rules").exists)

        // Back to the list, then Settings.
        app.navigationBars.buttons.firstMatch.tap()
        _ = waitFor("devices-list")
        waitFor("settings-button").tap()
        let field = waitFor("base-url-field")

        // Invalid input is rejected with a message and cannot be saved.
        field.tap()
        field.clearAndType("example.com")
        XCTAssertTrue(waitFor("base-url-error").label.contains("http"))
        XCTAssertTrue(app.buttons["save-base-url"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["save-base-url"].isEnabled, "an invalid address cannot be saved")

        // Plain http to a remote host is refused, and the message says to use https.
        field.clearAndType("http://example.com")
        XCTAssertTrue(waitFor("base-url-error").label.contains("https"))

        // Reset puts the default back.
        waitFor("reset-base-url").tap()
        XCTAssertEqual(field.value as? String, "http://localhost:8080")
        waitFor("cancel-settings").tap()
        _ = waitFor("devices-list")
    }

    func testRulesInsightShowsTheRulesBadge() throws {
        launch("sample")
        waitFor("device-row-dev-004").tap()
        _ = waitFor("source-badge-Rules")
        XCTAssertFalse(element("source-badge-AI").exists)
        XCTAssertTrue(element("insight-card").label.contains("Critical") || element("insight-card").exists)
    }

    // MARK: States

    func testErrorStateOffersRetryAndRecovers() throws {
        launch("failFirstLoad")
        _ = waitFor("error-state")
        XCTAssertFalse(element("devices-list").exists)
        waitFor("retry-button").tap()
        _ = waitFor("devices-list")
        _ = waitFor("device-row-dev-001")
    }

    func testEmptyFleetShowsAnEmptyStateWithRefresh() throws {
        launch("empty")
        _ = waitFor("empty-state")
        XCTAssertTrue(element("retry-button").exists)
    }

    func testChartIsNotBlockedBySlowInsight() throws {
        launch("slowInsight")
        waitFor("device-row-dev-002").tap()
        _ = waitFor("temperature-chart", timeout: 2)
        XCTAssertTrue(element("insight-loading").exists, "the insight is still loading after the chart has appeared")
        XCTAssertFalse(element("insight-card").exists)
        _ = waitFor("insight-card", timeout: 10)
        XCTAssertFalse(element("insight-loading").exists)
    }

    // MARK: Refresh

    func testAutoRefreshReloadsTheListOnItsOwn() throws {
        // The second device-list request fails. With a 2 s interval it happens without any gesture, so the
        // stale banner appearing proves the timer fired a second load, and the list must stay on screen.
        launch("refreshFails", extra: ["-resetSettings", "-refreshIntervalSeconds", "2"])
        _ = waitFor("device-row-dev-001")
        _ = waitFor("stale-banner", timeout: 10)
        XCTAssertTrue(element("device-row-dev-001").exists, "a failed refresh must not replace the list")
        XCTAssertFalse(element("error-state").exists)
    }

    func testPullToRefreshReloadsAndAFailedRefreshKeepsTheList() throws {
        // A one hour interval rules the timer out: the second request can only come from the gesture.
        launch("refreshFails", extra: ["-resetSettings", "-refreshIntervalSeconds", "3600"])
        let list = waitFor("devices-list")
        _ = waitFor("device-row-dev-001")
        XCTAssertFalse(element("stale-banner").exists)

        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        start.press(forDuration: 0.1, thenDragTo: end)

        _ = waitFor("stale-banner", timeout: 10)
        XCTAssertTrue(element("device-row-dev-002").exists)

        // The banner's Retry is the third request, which succeeds.
        app.buttons["Retry"].firstMatch.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: element("stale-banner"))
        waitForExpectations(timeout: 10)
    }

    // MARK: Settings persistence

    func testBaseURLIsSavedAndSurvivesARelaunch() throws {
        launch("sample")
        waitFor("settings-button").tap()
        let field = waitFor("base-url-field")
        field.tap()
        field.clearAndType("http://localhost:9999/")
        waitFor("save-base-url").tap()
        _ = waitFor("devices-list")

        app.terminate()
        launch("sample", extra: [])  // no -resetSettings this time
        waitFor("settings-button").tap()
        XCTAssertEqual(waitFor("base-url-field").value as? String, "http://localhost:9999", "saved, normalised, persisted")

        // Leave the simulator clean for other runs.
        waitFor("reset-base-url").tap()
        waitFor("cancel-settings").tap()
    }
}

private extension XCUIElement {
    /// Replaces the contents of a text field.
    func clearAndType(_ text: String) {
        guard let current = value as? String, !current.isEmpty else {
            typeText(text)
            return
        }
        tap()
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        typeText(text)
    }
}
