import XCTest

/// The Groups tab lists the signed-in member's groups and opens each group's page.
@MainActor
final class GroupsTabUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testGroupsListMembershipsAndOpenTheGroupWithItsHuddlz() {
        let app = launch(groupsResponses: [["status": 200, "body": page([neighbors, runners])]])
        openGroups(app)
        XCTAssertTrue(app.buttons["group-neighbors"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["group-neighbors"].label.contains("Juniper Neighbors"))
        XCTAssertTrue(app.buttons["group-neighbors"].label.contains("Austin, TX"))
        XCTAssertTrue(app.buttons["group-runners"].label.contains("River Runners"))
        XCTAssertFalse(app.buttons["Load more groups"].exists)

        app.buttons["group-neighbors"].tap()
        XCTAssertTrue(app.staticTexts["Neighbors who love getting outside."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["huddl-coffee"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["group-runners"].waitForExistence(timeout: 5))
    }

    func testJoiningFromExploreAddsTheGroupToYourGroups() {
        let app = launch(groupsResponses: [["status": 200, "body": page([])], ["status": 200, "body": page([neighbors])]], extraRoutes: [
            ["path": "/api/json/groups/search", "query": [:], "responses": [["status": 200, "body": page([neighbors, runners])]]],
            ["path": "/api/json/groups/mine", "query": ["filter[id][eq]": "neighbors"],
             "responses": [["status": 200, "body": page([])], ["status": 200, "body": #"{"data":[{"id":"neighbors","attributes":{"owned_by_me":false}}]}"#]]],
            ["path": "/api/json/group_members/join", "query": [:], "responses": [["status": 201, "body": #"{"data":{"id":"membership"}}"#]]]
        ])
        openGroups(app)
        XCTAssertTrue(app.buttons["Explore groups"].waitForExistence(timeout: 10))
        app.buttons["Explore groups"].tap()
        XCTAssertTrue(app.buttons["group-neighbors"].waitForExistence(timeout: 10))
        app.buttons["group-neighbors"].tap()
        XCTAssertTrue(app.buttons["Join group"].waitForExistence(timeout: 10))
        app.buttons["Join group"].tap()
        XCTAssertTrue(app.staticTexts["You’re a member"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Your groups"].tap()
        XCTAssertTrue(app.textFields["Search groups"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["group-neighbors"].waitForExistence(timeout: 10))
    }

    func testVisitorReturnsToGroupAfterSigningIn() {
        let app = launch(groupsResponses: [["status": 200, "body": page([])]], extraRoutes: [
            ["path": "/api/json/groups/search", "query": [:], "responses": [["status": 200, "body": page([neighbors])]]],
            ["path": "/api/json/groups/mine", "query": ["filter[id][eq]": "neighbors"], "responses": [["status": 200, "body": page([])]]]
        ], visitor: true)
        openGroups(app)
        XCTAssertTrue(app.buttons["group-neighbors"].waitForExistence(timeout: 10))
        app.buttons["group-neighbors"].tap()
        XCTAssertTrue(app.buttons["Sign in to join"].waitForExistence(timeout: 10))
        app.buttons["Sign in to join"].tap()
        app.textFields["Email"].typeAfterFocusing("neighbor@example.com")
        app.secureTextFields["Password"].typeAfterFocusing("sample-password\n")
        XCTAssertTrue(app.buttons["Join group"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.staticTexts["Juniper Neighbors"].exists)
    }

    private func openGroups(_ app: XCUIApplication) {
        let groups = app.buttons["Groups"].firstMatch
        XCTAssertTrue(groups.waitForExistence(timeout: 5))
        groups.tap()
    }

    private func launch(groupsResponses: [[String: Any]], extraRoutes: [[String: Any]] = [], visitor: Bool = false) -> XCUIApplication {
        let user = #"{"id":"neighbor","email":"neighbor@example.com","display_name":"Our Neighbor"}"#
        let group = #"{"data":{"type":"group","id":"neighbors","attributes":{"name":"Juniper Neighbors","is_public":true,"description":"Neighbors who love getting outside.","location":"Austin, TX"}}}"#
        let routes: [[String: Any]] = extraRoutes + [
            ["path": "/api/json/groups/mine", "query": ["page[limit]": "20"], "responses": groupsResponses],
            ["path": "/api/json/groups/neighbors", "query": [:], "responses": [["status": 200, "body": group]]],
            ["path": "/api/json/huddlz/by_group", "query": ["group_id": "neighbors"],
             "responses": [["status": 200, "body": "{\"data\":[\(coffee)]}"]]],
            ["path": "/api/json/huddlz", "query": [:], "responses": [["status": 200, "body": "{\"data\":[]}"]]],
            ["path": "/api/auth/me", "query": [:], "responses": [["status": 200, "body": "{\"user\":\(user)}"]]],
            ["path": "/api/auth/sign_out", "query": [:], "responses": [["status": 204, "body": ""]]],
            ["path": "/api/auth/sign_in", "query": [:],
             "responses": [["status": 200, "body": "{\"token\":\"fixture-token\",\"user\":\(user)}"]]],
            ["path": "/api/json/profile", "query": [:], "responses": [["status": 503, "body": "{}"]]]
        ]
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HUDDLZ_UI_SESSION_ID"] = UUID().uuidString
        app.launchEnvironment["HUDDLZ_UI_HTTP_SCRIPT"] = String(decoding: try! JSONSerialization.data(withJSONObject: routes), as: UTF8.self)
        app.launchEnvironment["HUDDLZ_UI_MAP_SCRIPT"] = "[]"
        if visitor {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
            app.launch()
        } else { app.launchWithSavedSession() }
        return app
    }

    private func page(_ groups: [String], next: String? = nil) -> String {
        let link = next.map { "\"\($0)\"" } ?? "null"
        return "{\"data\":[\(groups.joined(separator: ","))],\"links\":{\"next\":\(link)}}"
    }

    private let neighbors = #"{"type":"group","id":"neighbors","attributes":{"name":"Juniper Neighbors","location":"Austin, TX","time_zone":"America/Chicago","is_public":true,"slug":"juniper-neighbors","latitude":30.27,"longitude":-97.74}}"#
    private let runners = #"{"type":"group","id":"runners","attributes":{"name":"River Runners","location":"Portland, OR","time_zone":"America/Los_Angeles","is_public":true,"slug":"river-runners","latitude":45.52,"longitude":-122.68}}"#
    private let coffee = #"{"type":"huddl","id":"coffee","attributes":{"title":"Coffee with neighbors","description":"Bring a mug.","starts_at":"2026-09-10T13:00:00Z","ends_at":"2026-09-10T14:00:00Z","time_zone":"America/Chicago","event_type":"virtual","status":"upcoming"}}"#
}
