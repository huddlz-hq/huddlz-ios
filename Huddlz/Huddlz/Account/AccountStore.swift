import Foundation

import Observation

@MainActor
@Observable
final class AccountStore {
    private(set) var user: AccountUser? {
        didSet {
            if oldValue?.id != user?.id {
                sessionRevision = UUID()
                searchBadges.clear()
                homeCity = nil
                savedCity = nil
            }
        }
    }
    private var sessionRevision = UUID()
    private(set) var homeCity: DiscoveryPlace?
    private(set) var savedCity: DiscoveryPlace?
    private(set) var isBusy = false
    private(set) var message: String?
    private(set) var canRetrySession = false
    /// False until the saved session has been checked once, so the first search can wait to run as this person.
    private(set) var hasCheckedSession = false
    /// Nobody is signed in, as opposed to a session that is still being checked or could not be.
    var isSignedOut: Bool { user == nil && hasCheckedSession && !canRetrySession && !isRestoring }
    private var isRestoring = false
    let searchBadges = SearchBadgeStore()
    private(set) var attendanceRevision = UUID()
    private(set) var membershipRevision = UUID()
    /// Changes whenever this person blocks or unblocks someone, so lists drop or restore their huddlz.
    private(set) var blockRevision = UUID()
    private let tokens: SessionTokenStore
    private let client: AccountClient
    #if DEBUG
    private var initialUITestToken: String?
    #endif

    init(client: AccountClient? = nil, tokens: SessionTokenStore? = nil) {
        let client = client ?? AccountClient()
        self.client = client
        let storage: SessionTokenStore
        if let tokens {
            storage = tokens
        } else {
            var service = "com.huddlz.Huddlz.session"
            #if DEBUG
            if ServerConfiguration.usesTestFixtures {
                let id = ProcessInfo.processInfo.environment["HUDDLZ_UI_SESSION_ID"] ?? UUID().uuidString
                service += ".tests." + id
            }
            #endif
            storage = SessionTokenStore(service: service)
            #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if environment["HUDDLZ_UI_HTTP_SCRIPT"] != nil, environment["HUDDLZ_UI_SESSION_ID"] != nil {
                initialUITestToken = environment["HUDDLZ_UI_INITIAL_TOKEN"]
            }
            #endif
        }
        self.tokens = storage.forServer(client.baseURL)
    }

    func restore() async {
        guard !isBusy else { return }
        isBusy = true
        isRestoring = true
        canRetrySession = false
        message = nil
        defer {
            isBusy = false
            isRestoring = false
            hasCheckedSession = true
        }
        do {
            #if DEBUG
            // Seed only the isolated UI-test Keychain, then use normal session restoration.
            if let token = initialUITestToken {
                initialUITestToken = nil
                try await tokens.save(token)
            }
            #endif
            guard let token = try await tokens.load() else { user = nil; return }
            user = try await client.currentUser(token: token)
        } catch AccountError.unauthorized {
            user = nil
            do {
                try await tokens.clear()
                message = "Your session has expired. Please sign in again."
            } catch {
                canRetrySession = true
                message = "Couldn’t clear your saved session. Please try again."
            }
        } catch is CancellationError {
            canRetrySession = true
        } catch {
            canRetrySession = true
            message = "Couldn’t check your account. Check your connection and try again."
        }
    }

    func searchDefaults() async throws -> ProfileSearchDefaults? {
        guard let userID = user?.id else { return nil }
        let defaults = try await forCurrentUser { token in
            try await client.searchDefaults(token: token, userID: userID)
        }
        if savedCity == nil { homeCity = defaults.homeLocation?.place }
        return defaults
    }

    func attendance(huddlID: String) async throws -> AttendanceState {
        guard let userID = user?.id, let token = try await tokens.load() else { throw AccountError.unauthorized }
        let attendance = try await client.attendance(huddlID: huddlID, token: token)
        guard user?.id == userID else { throw CancellationError() }
        try Task.checkCancellation()
        return attendance
    }

    func changeAttendance(huddlID: String, action: RSVPAction) async throws -> AttendanceState {
        let session = sessionRevision
        guard let userID = user?.id, let token = try await tokens.load() else { throw AccountError.unauthorized }
        guard session == sessionRevision else { throw CancellationError() }
        do {
            let attendance = try await client.changeAttendance(huddlID: huddlID, action: action, token: token)
            guard user?.id == userID, session == sessionRevision else { throw CancellationError() }
            try Task.checkCancellation()
            searchBadges.update(attendance, for: huddlID, userID: userID)
            attendanceRevision = UUID()
            return attendance
        } catch AccountError.unauthorized {
            guard user?.id == userID, session == sessionRevision else { throw CancellationError() }
            isBusy = true
            defer { isBusy = false }
            user = nil
            canRetrySession = false
            try? await tokens.clear()
            throw RSVPError(message: "Your session expired. Please sign in again.")
        } catch {
            guard user?.id == userID, session == sessionRevision else { throw CancellationError() }
            throw error
        }
    }

    func joiningLink(huddlID: String) async throws -> URL? {
        guard let userID = user?.id, let token = try await tokens.load() else { throw AccountError.unauthorized }
        let link = try await client.joiningLink(huddlID: huddlID, token: token)
        guard user?.id == userID else { throw CancellationError() }
        try Task.checkCancellation()
        return link
    }

    func attendances(huddlIDs: Set<String>) async throws -> [String: AttendanceState] {
        guard let userID = user?.id, let token = try await tokens.load() else { throw AccountError.unauthorized }
        let states = try await client.attendances(huddlIDs: huddlIDs, token: token)
        guard user?.id == userID else { throw CancellationError() }
        try Task.checkCancellation()
        return states
    }

    func agenda() async throws -> [AgendaEntry] {
        try await forCurrentUser { token in try await client.agenda(token: token) }
    }

    func membership(groupID: String) async throws -> GroupMembershipStore.State {
        try await forCurrentUser { token in try await client.membership(groupID: groupID, token: token) }
    }

    func joinGroup(_ id: String) async throws {
        try await forCurrentUser { token in try await client.joinGroup(id, token: token) }
        membershipRevision = UUID()
    }

    func leaveGroup(_ id: String) async throws {
        try await forCurrentUser { token in try await client.leaveGroup(id, token: token) }
        membershipRevision = UUID()
        // Leaving releases the member’s spots in members-only huddlz.
        attendanceRevision = UUID()
    }

    func groups() async throws -> GroupsPage {
        try await forCurrentUser { token in try await client.groups(token: token) }
    }

    func groupsPage(at url: URL) async throws -> GroupsPage {
        try await forCurrentUser { token in try await client.groupsPage(at: url, token: token) }
    }

    /// The session token for browsing as this person, or nil to browse as a visitor.
    func browsingToken() async -> String? {
        guard user != nil else { return nil }
        return try? await tokens.load()
    }

    func isOwn(_ subject: ModerationSubject) async throws -> Bool {
        try await forCurrentUser { token in try await client.isOwn(subject, token: token) }
    }

    func report(_ subject: ModerationSubject, reason: ReportReason, details: String) async throws {
        try await forCurrentUser { token in
            try await client.report(subject, reason: reason, details: details, token: token)
        }
    }

    func block(_ subject: ModerationSubject) async throws {
        try await forCurrentUser { token in try await client.block(subject, token: token) }
        blockRevision = UUID()
    }

    func blockedPeople() async throws -> [BlockedPerson] {
        try await forCurrentUser { token in try await client.blockedPeople(token: token) }
    }

    func unblock(_ person: BlockedPerson) async throws {
        try await forCurrentUser { token in try await client.unblock(person, token: token) }
        blockRevision = UUID()
    }

    func registerPhone(deviceToken: String) async throws -> String {
        try await forCurrentUser { token in try await client.registerPhone(deviceToken: deviceToken, token: token) }
    }

    func removePhone(_ id: String) async throws {
        try await forCurrentUser { token in try await client.removePhone(id, token: token) }
    }

    func notificationKinds() async throws -> NotificationKinds {
        try await forCurrentUser { token in try await client.notificationKinds(token: token) }
    }

    func setNotificationKind(_ key: String, enabled: Bool) async throws {
        try await forCurrentUser { token in try await client.setNotificationKind(key, enabled: enabled, token: token) }
    }

    /// Runs an authenticated request and discards its result if the account changed meanwhile.
    private func forCurrentUser<Value>(_ request: (String) async throws -> Value) async throws -> Value {
        let session = sessionRevision
        guard let userID = user?.id, let token = try await tokens.load() else { throw AccountError.unauthorized }
        guard session == sessionRevision else { throw CancellationError() }
        do {
            let value = try await request(token)
            guard user?.id == userID, session == sessionRevision else { throw CancellationError() }
            try Task.checkCancellation()
            return value
        } catch AccountError.unauthorized {
            guard user?.id == userID, session == sessionRevision else { throw CancellationError() }
            isBusy = true
            defer { isBusy = false }
            user = nil
            canRetrySession = false
            try? await tokens.clear()
            message = "Your session has expired. Please sign in again."
            throw AccountError.unauthorized
        }
    }

    func saveDisplayName(_ name: String) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isBusy, let current = user, !trimmed.isEmpty else { throw AccountError.unavailable }
        isBusy = true
        defer { isBusy = false }
        let saved = try await forCurrentUser { token in
            try await client.saveDisplayName(userID: current.id, token: token, name: trimmed)
        }
        user = AccountUser(id: current.id, email: current.email, displayName: saved, avatarUrl: current.avatarUrl)
    }

    func saveHomeLocation(_ place: DiscoveryPlace) async throws {
        guard !isBusy, let user else { throw AccountError.unavailable }
        isBusy = true
        defer { isBusy = false }
        try await forCurrentUser { token in
            try await client.saveHomeLocation(userID: user.id, token: token, place: place)
        }
        savedCity = place
        homeCity = place
    }

    /// Signs out. The phone, if it gets notifications, is removed first, while the session can still do it.
    func signOut(phoneID: String? = nil) async {
        guard !isBusy else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            let token = try await tokens.load()
            try await tokens.clear()
            user = nil
            canRetrySession = false
            if let token {
                if let phoneID { try? await client.removePhone(phoneID, token: token) }
                do {
                    try await client.signOut(token: token)
                } catch AccountError.unauthorized {
                    // The server already considers this session invalid.
                } catch {
                    message = "Signed out on this device. Couldn’t end the session on the server."
                }
            }
        } catch {
            message = "Couldn’t remove your saved session. Please try signing out again."
        }
    }

    /// Deletes the account on the server, then forgets it on this device.
    /// Returns a message to show beside the password when the server refuses.
    func deleteAccount(password: String) async -> String? {
        guard !isBusy, user != nil else { return nil }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            guard let token = try await tokens.load() else { throw AccountError.unauthorized }
            try await client.deleteAccount(token: token, password: password)
        } catch let error as AccountDeletionError {
            return error.message
        } catch AccountError.unauthorized {
            user = nil
            canRetrySession = false
            try? await tokens.clear()
            message = "Your session has expired. Sign in again to delete your account."
            return nil
        } catch AccountError.rateLimited {
            return "Too many attempts. Please try again later."
        } catch is URLError {
            return "Couldn’t delete your account. Check your connection and try again."
        } catch {
            return "Couldn’t delete your account. Please try again later."
        }
        user = nil
        canRetrySession = false
        try? await tokens.clear()
        message = "Your account was deleted."
        return nil
    }

    func clearMessage() {
        guard !isBusy else { return }
        message = nil
    }

    func register(displayName: String, email: String, password: String, confirmation: String, legalAcceptance: Bool) async {
        guard !isBusy, legalAcceptance else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            let session = try await client.register(displayName: displayName, email: email, password: password,
                                                    confirmation: confirmation, legalAcceptance: legalAcceptance)
            try await tokens.save(session.token)
            canRetrySession = false
            user = session.user
            sessionRevision = UUID()
        } catch AccountError.invalidRegistration(let feedback) {
            message = feedback
        } catch AccountError.rateLimited {
            message = "Too many attempts. Please try again later."
        } catch TokenStoreError.unavailable {
            message = "Your account was created, but we couldn’t save your sign-in. Please return to sign in."
        } catch {
            message = "Couldn’t create your account. Check your connection and try again."
        }
    }

    func signIn(email: String, password: String) async {
        guard !isBusy else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            let session = try await client.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            try await tokens.save(session.token)
            canRetrySession = false
            user = session.user
            sessionRevision = UUID()
        } catch TokenStoreError.unavailable {
            message = "Couldn’t save your session securely. Please try again."
        } catch AccountError.unauthorized {
            message = "The email or password is incorrect. Try again."
        } catch AccountError.rateLimited {
            message = "Too many sign-in attempts. Please try again later."
        } catch {
            message = "Couldn’t sign in. Check your connection and try again."
        }
    }
}

struct RegistrationPasswords {
    var password = ""
    var confirmation = ""

    var feedback: String? {
        guard !confirmation.isEmpty else { return nil }
        if password.count < 8 { return "Use at least 8 characters for your password." }
        return password == confirmation ? nil : "The passwords don’t match."
    }
}
