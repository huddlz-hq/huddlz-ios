import XCTest

@MainActor
final class NotificationsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testTurningNotificationsOnChoosingAKindAndTurningThemOff() {
        let app = makeApp()
        app.launchWithSavedSession()
        openNotifications(app)
        let allow = app.switches["Allow notifications"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10))
        XCTAssertFalse(isOn(allow))
        // Nothing to choose until notifications are on.
        XCTAssertFalse(app.switches["1-hour reminder"].exists)

        flip(allow)
        let reminder = app.switches["1-hour reminder"]
        allowInSystemPrompt(until: reminder)
        XCTAssertTrue(reminder.exists)
        XCTAssertTrue(isOn(reminder))
        XCTAssertTrue(app.staticTexts["A huddl was cancelled"].exists)
        flip(reminder)
        XCTAssertTrue(wait(for: reminder, on: false))

        app.buttons["Close notifications"].tap()
        XCTAssertTrue(app.buttons["Notifications, On"].waitForExistence(timeout: 10))

        // The choice outlives the app.
        app.terminate()
        app.launch()
        openNotifications(app)
        XCTAssertTrue(allow.waitForExistence(timeout: 10))
        XCTAssertTrue(wait(for: allow, on: true))
        flip(allow)
        XCTAssertTrue(wait(for: allow, on: false))
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 10))
    }

    private func openNotifications(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Account"].waitForExistence(timeout: 60))
        app.buttons["Account"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Notifications'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
    }

    /// iOS asks once per install, so a simulator that ran this before does not ask again.
    /// One that has just started can take most of a minute to ask.
    private func allowInSystemPrompt(until choices: XCUIElement) {
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        for _ in 0..<60 where !choices.waitForExistence(timeout: 1) {
            if allow.exists { allow.tap() }
        }
    }

    /// A tap on the middle of a SwiftUI toggle lands on its label, which does nothing.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -30, dy: 0)).tap()
    }

    private func isOn(_ toggle: XCUIElement) -> Bool { toggle.value as? String == "1" }

    private func wait(for toggle: XCUIElement, on: Bool) -> Bool {
        let changed = expectation(for: NSPredicate(format: "value == %@", on ? "1" : "0"), evaluatedWith: toggle)
        return XCTWaiter.wait(for: [changed], timeout: 10) == .completed
    }

    private func makeApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HUDDLZ_UI_SESSION_ID"] = UUID().uuidString
        let user = #"{"user":{"id":"neighbor","email":"neighbor@example.com","display_name":"Our Neighbor"}}"#
        let kinds = #"{"switches":[{"key":"huddl_reminder_1h","label":"1-hour reminder","enabled":true}],"always_sent":[{"key":"huddl_cancelled","label":"A huddl was cancelled"}]}"#
        let routes: [[String: Any]] = [
            route("/api/json/huddlz", body: #"{"data":[]}"#),
            route("/api/auth/me", body: user),
            route("/api/json/push_devices", status: 201, body: #"{"data":{"type":"push_device","id":"phone"}}"#),
            route("/api/json/push_devices/phone", body: #"{"data":null}"#),
            route("/api/json/push_settings", body: kinds)
        ]
        app.launchEnvironment["HUDDLZ_UI_HTTP_SCRIPT"] = String(decoding: try! JSONSerialization.data(withJSONObject: routes), as: UTF8.self)
        return app
    }

    private func route(_ path: String, status: Int = 200, body: String) -> [String: Any] {
        ["path": path, "query": [:] as [String: String], "responses": [["status": status, "body": body]]]
    }
}
