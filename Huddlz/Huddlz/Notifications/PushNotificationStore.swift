import CryptoKit
import Foundation
import Observation

/// Whether this phone shows notifications for the person signed in, and the page a tapped one opens.
///
/// The choice belongs to one person on one phone. `sync` brings iOS and the server in line with it and is
/// the only thing that registers the phone. It runs whenever `request(for:)` changes, so signing in or out,
/// a new token from Apple and a return from Settings all lead to the same place.
@Observable
final class PushNotificationStore {
    enum Status {
        case off, turningOn, on
        /// The person wants notifications, but iOS does not allow them for this app.
        case blocked
        /// The server could not be told about this phone.
        case failed
    }

    /// One tap on a notification. Tapping two about the same page opens it twice.
    struct Tap: Equatable {
        let id = UUID()
        let page: NotificationPage
    }

    struct Request: Equatable {
        fileprivate let userID: String?
        fileprivate let isSignedOut: Bool
        fileprivate let deviceToken: String?
        fileprivate let change: UUID
    }

    private(set) var status = Status.off
    /// What the person chose. While iOS blocks notifications the choice still stands, and can be withdrawn.
    var isChosen: Bool { status != .off }
    private(set) var tap: Tap?
    private var deviceToken: String?
    private var change = UUID()
    private var isAsking = false
    /// The token the server has confirmed since launch.
    private var confirmedToken: String?
    /// The `change` whose registration failed, so that only a later one tries again.
    private var failedChange: UUID?
    private var removal: Task<Void, Never>?
    private let system: any PushSystem
    private let defaults: UserDefaults

    init(system: any PushSystem, defaults: UserDefaults = .standard) {
        self.system = system
        self.defaults = defaults
    }

    // MARK: Turning on and off

    func turnOn(account: AccountStore) async {
        guard let userID = account.user?.id else { return }
        // Before asking, so that turning off while iOS is still answering has the last word.
        setWanted(true, by: userID)
        status = .turningOn
        guard !isAsking else { return }
        isAsking = true
        await system.requestPermission()
        isAsking = false
        refresh()
    }

    /// Takes effect on this phone at once, even offline: iOS stops showing notifications,
    /// and Apple tells the server the phone is gone if the server cannot be reached now.
    func turnOff(account: AccountStore) async {
        guard let userID = account.user?.id else { return }
        let phoneID = phoneID(of: userID)
        setWanted(false, by: userID)
        status = .off
        disconnect()
        guard let phoneID else { return }
        let removal = Task { _ = try? await account.removePhone(phoneID) }
        self.removal = removal
        await removal.value
    }

    /// Checks again: permission may have changed in Settings, or the connection may be back.
    func refresh() { change = UUID() }

    func request(for account: AccountStore) -> Request {
        Request(userID: account.user?.id, isSignedOut: account.isSignedOut, deviceToken: deviceToken, change: change)
    }

    func sync(account: AccountStore) async {
        guard !isAsking else { return }
        guard let userID = account.user?.id else {
            status = .off
            // Not when the session merely could not be checked: that person is still signed in.
            if account.isSignedOut { disconnect() }
            return
        }
        // Whoever had notifications here before never got to sign out, so this phone is still theirs.
        if let registeredUser, registeredUser != userID { disconnect() }
        guard isWanted(by: userID) else {
            status = .off
            return
        }
        let permission = await system.permission()
        guard !Task.isCancelled, isWanted(by: userID) else { return }
        switch permission {
        // Their choice came along from another phone, where iOS had asked. Here they turn it on themselves.
        case .undecided: status = .off
        case .denied: status = .blocked
        case .allowed: await register(userID, account: account)
        }
    }

    private func register(_ userID: String, account: AccountStore) async {
        let attempt = change
        if failedChange == attempt {
            status = .failed
            return
        }
        // A phone the server already knows keeps its notifications while this launch confirms it,
        // unless Apple has given it a new token: the one the server has may no longer reach it.
        let isKnown = phoneID(of: userID) != nil
            && (deviceToken == nil || deviceToken.map(fingerprint) == defaults.string(forKey: Key.registeredToken))
        status = isKnown ? .on : .turningOn
        guard let deviceToken else {
            defaults.set(userID, forKey: Key.registeredUser)
            system.register()
            return
        }
        if confirmedToken == deviceToken { return }
        // Turned off and straight on again: the removal must not land after the new registration.
        await removal?.value
        guard !Task.isCancelled, self.deviceToken == deviceToken else { return }
        do {
            let phoneID = try await account.registerPhone(deviceToken: deviceToken)
            // Turned off while the server was answering. Were the answer kept, turning on again would skip the server.
            guard self.deviceToken == deviceToken else { return }
            defaults.set(phoneID, forKey: Key.phoneID)
            defaults.set(fingerprint(deviceToken), forKey: Key.registeredToken)
            confirmedToken = deviceToken
            status = .on
        } catch is CancellationError {
            return
        } catch AccountError.unauthorized {
            // Signed out, which starts another sync.
            return
        } catch {
            // URLSession reports a cancelled request as an error of its own.
            guard !Task.isCancelled, !isKnown, self.deviceToken == deviceToken else { return }
            // The server may still have this phone down as someone else’s, so nothing may arrive until it is theirs.
            disconnect()
            failedChange = attempt
            status = .failed
        }
    }

    /// Tells one token from another without keeping the token itself.
    private func fingerprint(_ deviceToken: String) -> String {
        Data(SHA256.hash(data: Data(deviceToken.utf8))).base64EncodedString()
    }

    // MARK: From iOS

    func received(deviceToken: Data) {
        // iOS can send one nobody asked for, or one asked for just before notifications were turned off.
        guard registeredUser != nil else { return }
        self.deviceToken = deviceToken.map { String(format: "%02x", $0) }.joined()
    }

    func registrationFailed() {
        if status == .turningOn { status = .failed }
    }

    func open(_ page: NotificationPage) { tap = Tap(page: page) }

    // MARK: What this phone remembers

    /// The server’s name for this phone while it is registered to this person.
    func phoneID(of userID: String) -> String? {
        registeredUser == userID ? defaults.string(forKey: Key.phoneID) : nil
    }

    /// Whose notifications this phone last asked Apple for.
    private var registeredUser: String? { defaults.string(forKey: Key.registeredUser) }

    private func disconnect() {
        if registeredUser != nil { system.unregister() }
        for key in [Key.registeredUser, Key.registeredToken, Key.phoneID] { defaults.removeObject(forKey: key) }
        deviceToken = nil
        confirmedToken = nil
    }

    private func isWanted(by userID: String) -> Bool {
        (defaults.stringArray(forKey: Key.wantedBy) ?? []).contains(userID)
    }

    private func setWanted(_ wanted: Bool, by userID: String) {
        var people = Set(defaults.stringArray(forKey: Key.wantedBy) ?? [])
        if wanted { people.insert(userID) } else { people.remove(userID) }
        defaults.set(people.sorted(), forKey: Key.wantedBy)
        change = UUID()
    }

    private enum Key {
        static let wantedBy = "notifications.wantedBy"
        static let registeredUser = "notifications.registeredUser"
        static let registeredToken = "notifications.registeredToken"
        static let phoneID = "notifications.phoneID"
    }
}
