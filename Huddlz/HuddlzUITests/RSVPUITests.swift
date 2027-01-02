import XCTest

@MainActor
final class RSVPUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testRSVPAndCancellationUpdateYourAttendance() {
        let app = makeApp(status: "none")
        var delayed = response("confirmed")
        delayed["delaySeconds"] = 5
        setRoutes(app, status: "none", rsvpResponses: [delayed], joiningResponses: [linkResponse(nil), linkResponse("https://example.com/room"), linkResponse(nil)])
        app.launchWithSavedSession()
        openHuddl(app)
        XCTAssertTrue(app.buttons["RSVP"].waitForExistence(timeout: 60))
        app.buttons["RSVP"].tap()
        XCTAssertFalse(app.buttons["RSVP"].isEnabled)
        XCTAssertTrue(app.staticTexts["Are you in?"].exists)
        finishCelebrating(app)
        XCTAssertTrue(app.staticTexts["You’re going"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Join online"].waitForExistence(timeout: 10))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "RSVP confirmed"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Cancel RSVP"].tap()
        XCTAssertTrue(app.buttons["Give up my spot"].waitForExistence(timeout: 5))
        app.buttons["Give up my spot"].tap()
        XCTAssertTrue(app.staticTexts["Are you in?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["RSVP"].exists)
        XCTAssertTrue(app.buttons["Join online"].waitForNonExistence(timeout: 10))
        signOut(app)
    }

    func testSignInReturnsToTheHuddlToFinishRSVP() {
        let app = makeApp(status: "none")
        app.launch()
        openHuddl(app)
        XCTAssertTrue(app.buttons["Sign in to RSVP"].waitForExistence(timeout: 5))
        app.buttons["Sign in to RSVP"].tap()
        XCTAssertTrue(app.staticTexts["Join huddlz to go to Coffee with neighbors."].waitForExistence(timeout: 5))
        app.buttons["I already have an account"].tap()
        app.textFields["Email"].typeAfterFocusing("neighbor@example.com")
        app.secureTextFields["Password"].typeAfterFocusing("sample-password\n")
        finishCelebrating(app)
        XCTAssertTrue(app.staticTexts["You’re going"].waitForExistence(timeout: 10))
        signOut(app)
    }

    func testJoinFullHuddlWaitlist() {
        let app = makeApp(status: "none")
        setRoutes(app, status: "none", rsvpResponses: [["status": 422, "body": #"{"errors":[{"detail":"This huddl is full"}]}"#]])
        app.launchWithSavedSession()
        openHuddl(app)
        XCTAssertTrue(app.buttons["RSVP"].waitForExistence(timeout: 60))
        app.buttons["RSVP"].tap()
        XCTAssertTrue(app.buttons["Join waitlist"].waitForExistence(timeout: 10))
        app.buttons["Join waitlist"].tap()
        XCTAssertTrue(app.staticTexts["You’re on the waitlist"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Leave waitlist"].exists)
    }

    /// The plaza fills the screen when you RSVP, and gives the huddl back when you are done.
    private func finishCelebrating(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["You’re going"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 10))
    }

    private func linkResponse(_ value: String?) -> [String: Any] {
        let body: [String: Any] = ["data": ["id": "coffee", "attributes": ["visible_virtual_link": value as Any? ?? NSNull()]]]
        return ["status": 200, "body": String(decoding: try! JSONSerialization.data(withJSONObject: body), as: UTF8.self)]
    }

    private func response(_ state: String) -> [String: Any] {
        ["status": 200, "body": "{\"data\":{\"id\":\"coffee\",\"attributes\":{\"attendance_state\":\"\(state)\"}}}"]
    }

    private func makeApp(status: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-hasSignedIn", "NO"]
        app.launchEnvironment["HUDDLZ_UI_SESSION_ID"] = UUID().uuidString
        setRoutes(app, status: status)
        return app
    }

    private func setRoutes(_ app: XCUIApplication, status: String, attendanceResponses: [[String: Any]]? = nil, rsvpResponses: [[String: Any]]? = nil, lifecycle: String = "upcoming", year: String = "2099", joiningResponses: [[String: Any]]? = nil) {
        let event = self.event.replacingOccurrences(of: "upcoming", with: lifecycle).replacingOccurrences(of: "2099", with: year)
        let user = #"{"id":"neighbor","email":"neighbor@example.com","display_name":"Our Neighbor"}"#
        let routes: [[String: Any]] = [
            route("/api/auth/sign_in", body: "{\"token\":\"fixture-token\",\"user\":\(user)}"),
            route("/api/auth/me", body: "{\"user\":\(user)}"),
            route("/api/auth/sign_out", body: "{}"),
            route("/api/json/profile", body: #"{"id":"neighbor","search_defaults":{"home_location":null,"distance_miles":25}}"#),
            ["path": "/api/json/huddlz", "query": ["fields[huddl]": "attendance_state"], "responses": [
                ["status": 200, "body": "{\"data\":[{\"id\":\"coffee\",\"attributes\":{\"attendance_state\":\"none\"}}]}"],
                ["status": 200, "body": "{\"data\":[{\"id\":\"coffee\",\"attributes\":{\"attendance_state\":\"confirmed\"}}]}"]]],
            ["path": "/api/json/huddlz/coffee", "query": ["fields[huddl]": "visible_virtual_link"], "responses": joiningResponses ?? [linkResponse(nil)]],
            route("/api/json/huddlz", body: "{\"data\":[\(event)]}"),
            ["path": "/api/json/huddlz/coffee", "query": ["fields[huddl]": "attendance_state"],
             "responses": attendanceResponses ?? [response(status)]],
            ["path": "/api/json/huddlz/coffee/rsvp", "query": [:], "responses": rsvpResponses ?? [response("confirmed")]],
            ["path": "/api/json/huddlz/coffee/join_waitlist", "query": [:], "responses": [response("waitlisted")]],
            route("/api/json/huddlz/coffee/cancel_rsvp", body: "{\"data\":{\"id\":\"coffee\",\"attributes\":{\"attendance_state\":\"none\"}}}"),
            route("/api/json/huddlz/coffee", body: "{\"data\":\(event)}")
        ]
        app.launchEnvironment["HUDDLZ_UI_HTTP_SCRIPT"] = String(decoding: try! JSONSerialization.data(withJSONObject: routes), as: UTF8.self)
    }

    private func openHuddl(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["huddl-coffee"].waitForExistence(timeout: 60))
        app.buttons["huddl-coffee"].tap()
        XCTAssertTrue(app.staticTexts["Bring a mug."].waitForExistence(timeout: 5))
    }

    private func signOut(_ app: XCUIApplication) {
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Account"].tap()
        XCTAssertTrue(app.buttons["Sign out"].waitForExistence(timeout: 60))
        app.buttons["Sign out"].tap()
        XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 60))
    }

    private func route(_ path: String, query: [String: String] = [:], body: String) -> [String: Any] {
        ["path": path, "query": query, "responses": [["status": 200, "body": body]]]
    }
    private let event = #"{"type":"huddl","id":"coffee","attributes":{"title":"Coffee with neighbors","description":"Bring a mug.","starts_at":"2099-09-10T13:00:00Z","ends_at":"2099-09-10T14:00:00Z","time_zone":"America/Chicago","event_type":"virtual","status":"upcoming"}}"#
}
