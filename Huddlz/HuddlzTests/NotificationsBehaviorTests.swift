import Foundation
import Testing
@testable import Huddlz

@MainActor
struct NotificationsBehaviorTests {
    // MARK: This phone

    @Test("Turning notifications on asks once, then sends this person’s notifications to this phone")
    func turnOn() async throws {
        let phone = Phone()
        let app = await App(phone)
        await app.settle()
        #expect(app.notifications.status == .off)
        #expect(phone.timesAsked == 0)

        await app.turnOn()
        #expect(app.notifications.status == .on)
        #expect(phone.timesAsked == 1)
        let registration = try #require(app.server.registrations.first)
        #expect(registration == ["platform": "ios", "token": "00ff1a", "environment": "sandbox"])
        #expect(app.server.registrations.count == 1)
        #expect(app.server.phoneOwner == "neighbor")
    }

    @Test("Notifications stay on after the app restarts, and the phone checks in again")
    func staysOn() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        let reopened = await App(phone, server: app.server, defaults: app.defaults)
        await reopened.settle()
        #expect(reopened.notifications.status == .on)
        #expect(app.server.registrations.count == 2)

        // Coming back to the app does not check in every time.
        reopened.notifications.refresh()
        await reopened.settle()
        #expect(app.server.registrations.count == 2)
    }

    @Test("Turning notifications off stops them on this phone, even when the server cannot be reached", arguments: [200, 503])
    func turnOff(status: Int) async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()
        app.server.removalStatus = status

        await app.notifications.turnOff(account: app.account)
        await app.settle()
        #expect(app.notifications.status == .off)
        #expect(!phone.isRegistered)
        #expect(app.server.phoneOwner == (status == 200 ? nil : "neighbor"))

        let reopened = await App(phone, server: app.server, defaults: app.defaults)
        await reopened.settle()
        #expect(reopened.notifications.status == .off)
        #expect(!phone.isRegistered)
    }

    @Test("Turning notifications off and straight on again leaves them on")
    func quickChangeOfMind() async {
        let app = await App(Phone())
        await app.turnOn()
        app.server.holdsRemovals = true

        let turningOff = Task { await app.notifications.turnOff(account: app.account) }
        while app.server.heldRemovals.isEmpty { await Task.yield() }
        let turningOn = Task { await app.turnOn() }
        for _ in 0..<50 { await Task.yield() }
        app.server.releaseRemovals()
        await turningOff.value
        await turningOn.value

        #expect(app.notifications.status == .on)
        #expect(app.server.phoneOwner == "neighbor")
    }

    @Test("When iOS does not allow notifications, allowing them in Settings is all it takes")
    func blockedInSettings() async {
        let phone = Phone(answer: .denied)
        let app = await App(phone)
        await app.turnOn()
        #expect(app.notifications.status == .blocked)
        #expect(app.server.registrations.isEmpty)

        phone.current = .allowed
        app.notifications.refresh()
        await app.settle()
        #expect(app.notifications.status == .on)
        #expect(app.server.phoneOwner == "neighbor")
    }

    @Test("While iOS does not allow notifications, the choice can still be withdrawn")
    func withdrawnWhileBlocked() async {
        let phone = Phone(answer: .denied)
        let app = await App(phone)
        await app.turnOn()
        #expect(app.notifications.isChosen)

        await app.notifications.turnOff(account: app.account)
        await app.settle()
        #expect(!app.notifications.isChosen)

        phone.current = .allowed
        app.notifications.refresh()
        await app.settle()
        #expect(app.notifications.status == .off)
        #expect(app.server.registrations.isEmpty)
    }

    @Test("Turning notifications off while they are still being turned on leaves them off")
    func turnOffWhileTurningOn() async {
        let phone = Phone()
        let app = await App(phone)
        app.server.stallsRegistrations = true
        await app.notifications.turnOn(account: app.account)
        await app.notifications.sync(account: app.account)
        let registering = Task { await app.notifications.sync(account: app.account) }
        while app.server.log.last != "POST /api/json/push_devices" { await Task.yield() }

        await app.notifications.turnOff(account: app.account)
        registering.cancel()
        await app.notifications.sync(account: app.account)
        await registering.value
        #expect(app.notifications.status == .off)
        #expect(!phone.isRegistered)
    }

    @Test("Turning notifications off while iOS is still answering leaves them off")
    func turnOffWhileAsking() async {
        let phone = Phone()
        let app = await App(phone)
        phone.holdsAnswer = true
        let turningOn = Task { await app.turnOn() }
        while phone.heldAnswer == nil { await Task.yield() }

        await app.notifications.turnOff(account: app.account)
        phone.releaseAnswer()
        await turningOn.value
        #expect(app.notifications.status == .off)
        #expect(!phone.isRegistered)
        #expect(app.server.registrations.isEmpty)
    }

    @Test("Turning notifications off just as the server answers leaves them off, and they can be turned on again")
    func turnOffAsServerAnswers() async {
        let phone = Phone()
        let app = await App(phone)
        app.server.holdsRegistrations = true
        await app.notifications.turnOn(account: app.account)
        await app.notifications.sync(account: app.account)
        let registering = Task { await app.notifications.sync(account: app.account) }
        while app.server.heldRegistrations.isEmpty { await Task.yield() }

        await app.notifications.turnOff(account: app.account)
        app.server.releaseRegistrations()
        await registering.value
        #expect(app.notifications.status == .off)
        await app.settle()
        #expect(!phone.isRegistered)

        await app.turnOn()
        #expect(app.notifications.status == .on)
        #expect(phone.isRegistered)
        #expect(app.server.registrations.count == 2)
    }

    @Test("Turning notifications off while iOS is saying whether it allows them leaves them off")
    func turnOffWhileChecking() async {
        let phone = Phone(answer: .allowed)
        let app = await App(phone)
        await app.notifications.turnOn(account: app.account)
        phone.holdsAnswer = true
        let checking = Task { await app.notifications.sync(account: app.account) }
        while phone.heldAnswer == nil { await Task.yield() }

        await app.notifications.turnOff(account: app.account)
        phone.releaseAnswer()
        await checking.value
        await app.settle()
        #expect(app.notifications.status == .off)
        #expect(!phone.isRegistered)
    }

    @Test("A token Apple sends unasked changes nothing, and turning notifications off still stops them")
    func unaskedToken() async {
        let phone = Phone()
        let app = await App(phone)
        app.notifications.received(deviceToken: Data([0xaa]))
        await app.settle()
        #expect(app.server.registrations.isEmpty)

        await app.turnOn()
        #expect(app.notifications.status == .on)
        await app.notifications.turnOff(account: app.account)
        #expect(!phone.isRegistered)
        #expect(app.server.phoneOwner == nil)
    }

    @Test("A new token from Apple counts as on only once the server has it")
    func newToken() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        app.server.registrationStatus = 503
        phone.token = Data([0xaa])
        app.notifications.received(deviceToken: Data([0xaa]))
        await app.settle()
        #expect(app.notifications.status == .failed)

        app.server.registrationStatus = 201
        app.notifications.refresh()
        await app.settle()
        #expect(app.notifications.status == .on)
        #expect(app.server.registrations.last?["token"] == "aa")
    }

    @Test("Notifications stay on when the server cannot be reached after a restart")
    func restartOffline() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        app.server.registrationStatus = 503
        let reopened = await App(phone, server: app.server, defaults: app.defaults)
        await reopened.settle()
        #expect(reopened.notifications.status == .on)
        #expect(phone.isRegistered)
    }

    @Test("A phone that could not be registered says so, and a retry turns notifications on")
    func registrationFails() async {
        let app = await App(Phone())
        app.server.registrationStatus = 503
        await app.turnOn()
        #expect(app.notifications.status == .failed)

        app.server.registrationStatus = 201
        app.notifications.refresh()
        await app.settle()
        #expect(app.notifications.status == .on)
    }

    @Test("A phone Apple cannot reach says so instead of waiting forever")
    func appleRefuses() async {
        let phone = Phone()
        phone.token = nil
        let app = await App(phone)
        await app.turnOn()
        #expect(app.notifications.status == .turningOn)
        app.notifications.registrationFailed()
        #expect(app.notifications.status == .failed)
    }

    // MARK: Who is signed in

    @Test("Signing out stops notifications before the session ends; signing in again brings them back")
    func signOut() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        await app.account.signOut(phoneID: app.notifications.phoneID(of: "neighbor"))
        await app.settle()
        #expect(app.server.phoneOwner == nil)
        #expect(app.server.log.suffix(2) == ["DELETE /api/json/push_devices/phone", "DELETE /api/auth/sign_out"])
        #expect(!phone.isRegistered)

        await app.signIn()
        await app.settle()
        #expect(app.notifications.status == .on)
        #expect(phone.timesAsked == 1)
        #expect(app.server.phoneOwner == "neighbor")
    }

    @Test("Signing out stops notifications at once, however long the server takes")
    func signOutWhileServerStalls() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()
        app.server.holdsRemovals = true

        let signingOut = Task { await app.account.signOut(phoneID: app.notifications.phoneID(of: "neighbor")) }
        while app.server.heldRemovals.isEmpty { await Task.yield() }
        await app.settle()
        #expect(!phone.isRegistered)
        #expect(app.notifications.status == .off)

        app.server.releaseRemovals()
        await signingOut.value
        #expect(app.server.phoneOwner == nil)
    }

    @Test("Someone else who signs in on the phone chooses for themselves")
    func anotherPerson() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()
        await app.account.signOut(phoneID: app.notifications.phoneID(of: "neighbor"))
        await app.settle()

        app.server.person = "visitor"
        await app.signIn()
        await app.settle()
        #expect(app.notifications.status == .off)
        #expect(!phone.isRegistered)
        #expect(app.server.phoneOwner == nil)
    }

    @Test("Signing in after a session that could not be checked stops the last person’s notifications")
    func anotherPersonAfterUncheckedSession() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        app.server.sessionStatus = 503
        let reopened = await App(phone, server: app.server, defaults: app.defaults, tokens: app.tokens, signsIn: false)
        await reopened.account.restore()
        await reopened.settle()
        #expect(phone.isRegistered)

        app.server.person = "visitor"
        await reopened.signIn()
        await reopened.settle()
        #expect(reopened.notifications.status == .off)
        #expect(!phone.isRegistered)
    }

    @Test("A phone that could not be handed to the next person does not go back to the last one")
    func failedHandover() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        app.server.sessionStatus = 503
        let reopened = await App(phone, server: app.server, defaults: app.defaults, tokens: app.tokens, signsIn: false)
        await reopened.account.restore()
        app.server.person = "visitor"
        app.server.registrationStatus = 503
        await reopened.signIn()
        await reopened.turnOn()
        #expect(reopened.notifications.status == .failed)
        #expect(app.server.phoneOwner == "neighbor")
        #expect(!phone.isRegistered)

        app.server.registrationStatus = 201
        reopened.notifications.refresh()
        await reopened.settle()
        #expect(reopened.notifications.status == .on)
        #expect(phone.isRegistered)
        #expect(app.server.phoneOwner == "visitor")
    }

    @Test("A session found to have ended after a failed check stops notifications")
    func sessionEndsAfterFailedCheck() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()
        app.server.sessionStatus = 503
        await app.account.restore()
        await app.settle()
        #expect(phone.isRegistered)

        await #expect(throws: RSVPError.self) { try await app.account.changeAttendance(huddlID: "coffee", action: .reserve) }
        await app.settle()
        #expect(app.account.user == nil)
        #expect(!phone.isRegistered)
    }

    @Test("A session that ended elsewhere stops notifications; one that could not be checked does not")
    func sessionEnds() async {
        let phone = Phone()
        let app = await App(phone)
        await app.turnOn()

        app.server.sessionStatus = 503
        let offline = await App(phone, server: app.server, defaults: app.defaults, tokens: app.tokens, signsIn: false)
        await offline.account.restore()
        await offline.settle()
        #expect(phone.isRegistered)

        app.server.sessionStatus = 401
        await offline.account.restore()
        await offline.settle()
        #expect(offline.notifications.status == .off)
        #expect(!phone.isRegistered)
    }

    // MARK: Tapping one

    @Test("A tapped notification opens the page it is about")
    func destinations() throws {
        let site = ServerConfiguration.productionURL
        #expect(NotificationPage(payload: ["aps": [:], "huddl_id": "coffee"], website: site) == .huddl("coffee"))
        #expect(NotificationPage(payload: ["group_id": "neighbors"], website: site) == .group("neighbors"))
        let invitation = "https://huddlz.com/invitations/1"
        #expect(NotificationPage(payload: ["url": invitation], website: site) == .website(try #require(URL(string: invitation))))
        #expect(NotificationPage(payload: ["aps": [:]], website: site) == nil)
    }

    @Test("A notification never opens another website", arguments: [
        "https://example.com/", "http://huddlz.com/", "https://huddlz.com.example.com/", "https://huddlz.com:8443/",
        "https://example.com@huddlz.com/", "https://:example@huddlz.com/", "tel:5550100"
    ])
    func otherWebsites(url: String) {
        #expect(NotificationPage(payload: ["url": url], website: ServerConfiguration.productionURL) == nil)
    }

    @Test("Tapping two notifications about the same huddl opens it both times")
    func repeatedTaps() {
        let notifications = PushNotificationStore(system: Phone(), defaults: .temporary())
        notifications.open(.huddl("coffee"))
        let first = notifications.tap
        notifications.open(.huddl("coffee"))
        #expect(notifications.tap?.page == .huddl("coffee"))
        #expect(notifications.tap != first)
    }

    // MARK: Kinds

    @Test("Each kind can be switched on its own, and the rest are named as always sent")
    func switchOneKind() async throws {
        let app = await App(Phone())
        let store = NotificationKindsStore()
        await store.load(account: app.account)
        let reminder = try #require(store.kinds?.switches.first)
        #expect(reminder.label == "1-hour reminder")
        #expect(reminder.enabled)
        #expect(store.kinds?.alwaysSent.map(\.label) == ["A huddl was cancelled"])

        await store.set(reminder, enabled: false, account: app.account)
        #expect(app.server.savedKinds == [["huddl_reminder_1h": false]])
        #expect(store.kinds?.switches.map(\.enabled) == [false, false])
        #expect(store.errorMessage == nil)
    }

    @Test("A switch that could not be saved goes back and says so")
    func kindFails() async throws {
        let app = await App(Phone())
        let store = NotificationKindsStore()
        await store.load(account: app.account)
        app.server.kindsStatus = 503

        await store.set(try #require(store.kinds?.switches.first), enabled: false, account: app.account)
        #expect(store.kinds?.switches.first?.enabled == true)
        #expect(store.errorMessage == "Couldn’t save “1-hour reminder”. Please try again.")
        #expect(store.saving.isEmpty)

        await store.load(account: app.account)
        #expect(store.loadFailed)
        app.server.kindsStatus = 200
        await store.load(account: app.account)
        #expect(!store.loadFailed)
        #expect(store.kinds != nil)
    }
}

// MARK: - The app, the phone and the server

@MainActor
private final class App {
    let phone: Phone
    let server: Server
    let defaults: UserDefaults
    let tokens: SessionTokenStore
    let account: AccountStore
    let notifications: PushNotificationStore

    init(_ phone: Phone, server: Server = Server(), defaults: UserDefaults = .temporary(),
         tokens: SessionTokenStore = SessionTokenStore(service: "com.huddlz.tests.\(UUID())"), signsIn: Bool = true) async {
        self.phone = phone
        self.server = server
        self.defaults = defaults
        self.tokens = tokens
        account = AccountStore(client: AccountClient { try await server.respond(to: $0) }, tokens: tokens)
        notifications = PushNotificationStore(system: phone, defaults: defaults)
        phone.notifications = notifications
        guard signsIn else { return }
        // The app checks for a saved session before anyone can sign in.
        await account.restore()
        await signIn()
    }

    func signIn() async { await account.signIn(email: "neighbor@example.com", password: "sample-password") }

    func turnOn() async {
        await notifications.turnOn(account: account)
        await settle()
    }

    /// The app runs `sync` whenever its request changes, as SwiftUI’s `task(id:)` does.
    func settle() async {
        var handled: PushNotificationStore.Request
        repeat {
            handled = notifications.request(for: account)
            await notifications.sync(account: account)
        } while handled != notifications.request(for: account)
    }
}

@MainActor
private final class Phone: PushSystem {
    var current = PushPermission.undecided
    let answer: PushPermission
    var token: Data? = Data([0x00, 0xff, 0x1a])
    weak var notifications: PushNotificationStore?
    var holdsAnswer = false
    private(set) var heldAnswer: CheckedContinuation<Void, Never>?
    private(set) var timesAsked = 0
    private(set) var isRegistered = false

    init(answer: PushPermission = .allowed) { self.answer = answer }

    func permission() async -> PushPermission {
        if holdsAnswer { await withCheckedContinuation { heldAnswer = $0 } }
        return current
    }

    func releaseAnswer() {
        holdsAnswer = false
        heldAnswer?.resume()
        heldAnswer = nil
    }

    func requestPermission() async {
        if holdsAnswer { await withCheckedContinuation { heldAnswer = $0 } }
        guard case .undecided = current else { return }
        timesAsked += 1
        current = answer
    }

    func register() {
        isRegistered = true
        if let token { notifications?.received(deviceToken: token) }
    }

    func unregister() { isRegistered = false }
}

@MainActor
private final class Server {
    var person = "neighbor"
    var registrationStatus = 201
    var removalStatus = 200
    var sessionStatus = 200
    var kindsStatus = 200
    var holdsRemovals = false
    var stallsRegistrations = false
    var holdsRegistrations = false
    private(set) var phoneOwner: String?
    private(set) var registrations: [[String: String]] = []
    private(set) var savedKinds: [[String: Bool]] = []
    private(set) var log: [String] = []
    private(set) var heldRemovals: [CheckedContinuation<Void, Never>] = []
    private(set) var heldRegistrations: [CheckedContinuation<Void, Never>] = []

    func releaseRegistrations() {
        holdsRegistrations = false
        heldRegistrations.forEach { $0.resume() }
        heldRegistrations = []
    }

    func releaseRemovals() {
        holdsRemovals = false
        heldRemovals.forEach { $0.resume() }
        heldRemovals = []
    }

    func respond(to request: URLRequest) async throws -> (Data, URLResponse) {
        let route = "\(request.httpMethod ?? "GET") \(request.url!.path)"
        log.append(route)
        let user = "{\"id\":\"\(person)\",\"email\":\"\(person)@example.com\",\"display_name\":\"Someone\"}"
        let data = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["data"] as? [String: Any]
        switch route {
        case "POST /api/auth/sign_in":
            return HTTPFixture.response(request, body: "{\"token\":\"fixture-token\",\"user\":\(user)}")
        case "GET /api/auth/me":
            return HTTPFixture.response(request, body: "{\"user\":\(user)}", status: sessionStatus)
        case "PATCH /api/json/huddlz/coffee/rsvp":
            return HTTPFixture.response(request, body: "{}", status: 401)
        case "DELETE /api/auth/sign_out":
            return HTTPFixture.response(request, body: "", status: 204)
        case "POST /api/json/push_devices":
            if stallsRegistrations {
                // As URLSession reports a request whose task was cancelled.
                do { try await Task.sleep(for: .seconds(60)) } catch { throw URLError(.cancelled) }
            }
            if holdsRegistrations { await withCheckedContinuation { heldRegistrations.append($0) } }
            if registrationStatus == 201 {
                registrations.append(data?["attributes"] as? [String: String] ?? [:])
                phoneOwner = person
            }
            return HTTPFixture.response(request, body: #"{"data":{"type":"push_device","id":"phone"}}"#, status: registrationStatus)
        case "DELETE /api/json/push_devices/phone":
            if holdsRemovals { await withCheckedContinuation { heldRemovals.append($0) } }
            if removalStatus == 200 { phoneOwner = nil }
            return HTTPFixture.response(request, body: #"{"data":null}"#, status: removalStatus)
        case "PATCH /api/json/push_settings":
            if kindsStatus == 200 { savedKinds.append(data?["preferences"] as? [String: Bool] ?? [:]) }
            fallthrough
        case "GET /api/json/push_settings":
            return HTTPFixture.response(request, body: """
            {"switches":[{"key":"huddl_reminder_1h","label":"1-hour reminder","enabled":true},
                         {"key":"rsvp_confirmation","label":"Confirmation when I RSVP","enabled":false}],
             "always_sent":[{"key":"huddl_cancelled","label":"A huddl was cancelled"}]}
            """, status: kindsStatus)
        default:
            Issue.record("Unexpected request: \(route)")
            return HTTPFixture.response(request, body: "{}", status: 500)
        }
    }
}

private extension UserDefaults {
    static func temporary() -> UserDefaults { UserDefaults(suiteName: "com.huddlz.tests.\(UUID())")! }
}
