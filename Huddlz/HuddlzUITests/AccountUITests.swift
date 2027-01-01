import XCTest

@MainActor
final class AccountUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testRequestingPasswordResetShowsConfirmationAndKeepsEmailForSignIn() {
        let app = launch()
        app.buttons["Account"].tap()
        app.textFields["Email"].typeAfterFocusing("neighbor@example.com")
        app.buttons["Forgot password?"].tap()
        XCTAssertTrue(app.staticTexts["Reset your password"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.textFields["Email"].value as? String, "neighbor@example.com")
        app.buttons["Send reset link"].tap()
        XCTAssertTrue(app.staticTexts["If an account exists for this email, we’ll send a reset link."].waitForExistence(timeout: 5))
        app.buttons["Back to sign in"].tap()
        XCTAssertTrue(app.secureTextFields["Password"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.textFields["Email"].value as? String, "neighbor@example.com")
    }

    func testSigningInReturnsToBrowsingAndShowsTheAccount() {
        let app = launch()
        app.buttons["When: Any day"].tap()
        app.buttons["This week"].tap()
        signIn(app)
        XCTAssertTrue(app.buttons["When: This week"].exists)
        app.buttons["Account"].tap()
        XCTAssertTrue(app.staticTexts["Our Neighbor"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["neighbor@example.com"].exists)
        XCTAssertTrue(app.staticTexts["You’re signed in."].exists)
        signOut(app)
    }

    func testDeletingTheAccountAfterConfirmingReturnsToSignIn() {
        let app = launch(savedSession: true, deleteResponses: [
            ["status": 422, "body": #"{"errors":[{"field":"password","message":"That password isn’t right."}]}"#],
            ["status": 204, "body": ""]
        ])
        app.buttons["Account"].tap()
        XCTAssertTrue(app.staticTexts["Our Neighbor"].waitForExistence(timeout: 60))
        app.buttons["Delete account"].tap()
        XCTAssertTrue(app.staticTexts["Delete your account?"].waitForExistence(timeout: 5))
        app.secureTextFields["Password"].typeAfterFocusing("wrong-password\n")
        XCTAssertTrue(app.staticTexts["Delete your account?"].exists, "The Return key must not delete anything")
        app.buttons["Delete account"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["That password isn’t right."].waitForExistence(timeout: accountOperationTimeout))
        app.buttons["Keep my account"].tap()
        XCTAssertTrue(app.staticTexts["Our Neighbor"].waitForExistence(timeout: 5))
        app.buttons["Delete account"].tap()
        app.secureTextFields["Password"].typeAfterFocusing("sample-password")
        app.buttons["Delete account"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your account was deleted."].waitForExistence(timeout: accountOperationTimeout))
        XCTAssertTrue(app.buttons["Keep browsing"].exists)
        XCTAssertFalse(app.staticTexts["neighbor@example.com"].exists)
        app.terminate()
        app.launch()
        app.buttons["Account"].tap()
        XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 5))
    }

    private let user = #"{"id":"neighbor","email":"neighbor@example.com","display_name":"Our Neighbor"}"#

    private func launch(savedSession: Bool = false, signInResponses: [[String: Any]]? = nil, resetResponses: [[String: Any]]? = nil, deleteResponses: [[String: Any]]? = nil) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HUDDLZ_UI_SESSION_ID"] = UUID().uuidString
        let routes: [[String: Any]] = [
            ["path": "/api/auth/password_reset", "query": [:], "responses": resetResponses ?? [["status": 204, "body": ""]]],
            ["path": "/api/json/huddlz", "query": [:], "responses": [["status": 200, "body": "{\"data\":[]}"]]],
            ["path": "/api/auth/me", "query": [:], "responses": [["status": 200, "body": "{\"user\":\(user)}"]]],
            ["path": "/api/auth/sign_out", "query": [:], "responses": [["status": 204, "body": ""]]],
            ["path": "/api/auth/account", "query": [:], "responses": deleteResponses ?? [["status": 204, "body": ""]]],
            ["path": "/api/auth/sign_in", "query": [:], "responses": signInResponses ?? [
                ["status": 200, "body": "{\"token\":\"fixture-token\",\"user\":\(user)}"]]]
        ]
        app.launchEnvironment["HUDDLZ_UI_HTTP_SCRIPT"] = String(decoding: try! JSONSerialization.data(withJSONObject: routes), as: UTF8.self)
        if savedSession { app.launchWithSavedSession() } else { app.launch() }
        XCTAssertTrue(app.buttons["Account"].waitForExistence(timeout: 5))
        return app
    }

    private func signIn(_ app: XCUIApplication) {
        app.buttons["Account"].tap()
        app.textFields["Email"].typeAfterFocusing("neighbor@example.com")
        app.secureTextFields["Password"].typeAfterFocusing("sample-password\n")
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["Close account"])
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: accountOperationTimeout), .completed)
    }

    private func signOut(_ app: XCUIApplication) {
        app.buttons["Sign out"].tap()
        XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: accountOperationTimeout))
    }

    // Hosted Simulator Keychain operations can take tens of seconds. These waits
    // end as soon as the account operation completes; they are not performance tests.
    private let accountOperationTimeout: TimeInterval = 60
}
