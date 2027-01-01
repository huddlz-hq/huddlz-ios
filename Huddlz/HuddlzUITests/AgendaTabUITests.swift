import XCTest

/// The Agenda tab lists the signed-in member's upcoming RSVPs by day and opens each huddl.
@MainActor
final class AgendaTabUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testAgendaListsUpcomingRSVPsByDayAndOpensTheHuddl() {
        let app = launch(agendaResponses: [["status": 200, "body": page([hike, coffee])]])
        openAgenda(app)
        let coffeeRow = app.buttons["agenda-coffee"]
        let hikeRow = app.buttons["agenda-hike"]
        XCTAssertTrue(coffeeRow.waitForExistence(timeout: 5))
        XCTAssertTrue(coffeeRow.label.contains("Coffee with neighbors"))
        XCTAssertTrue(coffeeRow.label.contains("Going"))
        XCTAssertTrue(coffeeRow.label.contains("9:00"))
        XCTAssertTrue(hikeRow.label.contains("Riverside hike"))
        XCTAssertTrue(hikeRow.label.contains("Waitlisted"))
        // The next huddl is a ticket that says its own day. Everything after it goes under a day.
        XCTAssertTrue(coffeeRow.label.contains("Mon, Sep 14"))
        XCTAssertTrue(app.staticTexts["Tuesday, September 15"].exists)
        XCTAssertTrue(app.staticTexts["One going, one on the waitlist."].exists)
        // Soonest first, whatever order the API used.
        XCTAssertLessThan(coffeeRow.frame.minY, hikeRow.frame.minY)

        coffeeRow.tap()
        XCTAssertTrue(app.staticTexts["Bring a mug and meet your neighbors."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["You’re going"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(hikeRow.waitForExistence(timeout: 5))
    }

    func testEmptyAgendaOpensDiscover() {
        let app = launch(agendaResponses: [["status": 200, "body": page([])]])
        openAgenda(app)
        XCTAssertTrue(app.staticTexts["Nothing on your agenda"].waitForExistence(timeout: 5))
        app.buttons["Explore huddlz"].tap()
        XCTAssertTrue(app.textFields["Search huddlz"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Discover"].isSelected)
    }

    private func openAgenda(_ app: XCUIApplication) {
        XCTAssertTrue(app.tabBars.buttons["Agenda"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Agenda"].tap()
    }

    private func launch(agendaResponses: [[String: Any]]) -> XCUIApplication {
        let user = #"{"id":"neighbor","email":"neighbor@example.com","display_name":"Our Neighbor"}"#
        let routes: [[String: Any]] = [
            ["path": "/api/json/huddlz/upcoming", "query": ["filter[attendance_state][in][]": "confirmed"], "responses": agendaResponses],
            ["path": "/api/json/huddlz/coffee", "query": ["fields[huddl]": "attendance_state"],
             "responses": [["status": 200, "body": attendance("confirmed")], ["status": 200, "body": attendance("none")]]],
            ["path": "/api/json/huddlz/coffee/cancel_rsvp", "query": [:], "responses": [["status": 200, "body": attendance("none")]]],
            ["path": "/api/json/huddlz/coffee", "query": [:], "responses": [["status": 200, "body": "{\"data\":\(coffee)}"]]],
            ["path": "/api/json/huddlz", "query": [:], "responses": [["status": 200, "body": "{\"data\":[]}"]]],
            ["path": "/api/auth/me", "query": [:], "responses": [["status": 200, "body": "{\"user\":\(user)}"]]],
            ["path": "/api/json/profile", "query": [:], "responses": [["status": 503, "body": "{}"]]]
        ]
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HUDDLZ_UI_SESSION_ID"] = UUID().uuidString
        app.launchEnvironment["HUDDLZ_UI_HTTP_SCRIPT"] = String(decoding: try! JSONSerialization.data(withJSONObject: routes), as: UTF8.self)
        app.launchEnvironment["HUDDLZ_UI_MAP_SCRIPT"] = "[]"
        app.launchWithSavedSession()
        return app
    }

    private func attendance(_ state: String) -> String {
        "{\"data\":{\"id\":\"coffee\",\"attributes\":{\"attendance_state\":\"\(state)\"}}}"
    }

    private func page(_ events: [String]) -> String { "{\"data\":[\(events.joined(separator: ","))]}" }

    private var coffee: String {
        """
        {"type":"huddl","id":"coffee","attributes":{
          "title":"Coffee with neighbors","description":"Bring a mug and meet your neighbors.",
          "starts_at":"2099-09-14T13:00:00Z","ends_at":"2099-09-14T15:00:00Z",
          "time_zone":"America/New_York","event_type":"in_person",
          "physical_location":"Juniper Café","thumbnail_url":null,"status":"upcoming",
          "attendance_state":"confirmed"
        }}
        """
    }

    private var hike: String {
        """
        {"type":"huddl","id":"hike","attributes":{
          "title":"Riverside hike","description":"Bring water.",
          "starts_at":"2099-09-15T23:00:00Z","ends_at":"2099-09-16T01:00:00Z",
          "time_zone":"America/New_York","event_type":"in_person",
          "physical_location":"Riverside Park","thumbnail_url":null,"status":"upcoming",
          "attendance_state":"waitlisted"
        }}
        """
    }
}
