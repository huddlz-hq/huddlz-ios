import XCTest

/// The huddl page hands off to Apple's share sheet and new-event sheet. The rules behind them (the web link and
/// the zone name) are covered by HuddlDetailBehaviorTests.
@MainActor
final class HuddlPageUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testShareOffersTheHuddlsWebPage() {
        let app = openPicnic()
        app.buttons["Share"].tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let labelled = { (text: String) in sheet.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch }
        XCTAssertTrue(labelled("Picnic in the park").exists)
        // Reading List takes only web pages, so it appears only when the share is the huddl's link.
        XCTAssertTrue(labelled("Add to Reading List").exists)
    }

    func testAddToCalendarOpensANewEventFilledInWithTheHuddl() {
        let app = openPicnic()
        app.buttons["Add to Calendar"].tap()
        let title = app.textFields.matching(NSPredicate(format: "value == %@", "Picnic in the park")).firstMatch
        // The system editor can take more than ten seconds to start on a cold simulator.
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        // Leaving without saving asks to discard the filled-in event, then returns to the huddl.
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to Calendar"].isHittable)
    }

    private func openPicnic() -> XCUIApplication {
        let routes: [[String: Any]] = [
            ["path": "/api/json/huddlz/picnic", "query": [:], "responses": [["status": 200, "body": detail]]],
            ["path": "/api/json/huddlz", "query": [:], "responses": [["status": 200, "body": "{\"data\":[\(picnic)]}"]]]
        ]
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["TZ"] = "America/Chicago"
        app.launchEnvironment["HUDDLZ_UI_SESSION_ID"] = UUID().uuidString
        app.launchEnvironment["HUDDLZ_UI_HTTP_SCRIPT"] = String(decoding: try! JSONSerialization.data(withJSONObject: routes), as: UTF8.self)
        app.launchEnvironment["HUDDLZ_UI_MAP_SCRIPT"] = "[]"
        app.launch()
        XCTAssertTrue(app.buttons["huddl-picnic"].waitForExistence(timeout: 10))
        app.buttons["huddl-picnic"].tap()
        XCTAssertTrue(app.staticTexts["Saturday, September 12"].waitForExistence(timeout: 10))
        return app
    }

    private let about = """
        Bring a blanket and something to share. We'll set up by the big oak near the pond.

        Games start around noon: frisbee, cards, and a slow walk around the lake for anyone who wants one. Kids and dogs are welcome.

        If it rains we move to the pavilion. Look for the green flag.

        We'll bring lemonade, plates, and a first-aid kit. If you can, bring a dish that doesn't need a fridge; fruit, bread, and cookies always go fast.

        New to the group? Say hi to whoever is holding the clipboard and we'll introduce you around. Nobody needs to stay the whole afternoon.

        Street parking fills up fast, so try the garage on Oak Street.
        """

    private var picnic: String {
        let text = String(decoding: try! JSONSerialization.data(withJSONObject: [about]), as: UTF8.self).dropFirst().dropLast()
        return #"{"type":"huddl","id":"picnic","attributes":{"title":"Picnic in the park","description":\#(text),"starts_at":"2099-09-12T16:00:00Z","ends_at":"2099-09-12T19:00:00Z","time_zone":"America/Chicago","event_type":"virtual","status":"upcoming"},"relationships":{"group":{"data":{"type":"group","id":"neighbors"}}}}"#
    }

    private var detail: String {
        #"{"data":\#(picnic),"included":[{"type":"group","id":"neighbors","attributes":{"name":"Juniper Neighbors","slug":"juniper-neighbors"}}]}"#
    }
}
