import Foundation

struct AccountUser: Decodable, Equatable {
    let id: String
    let email: String
    let displayName: String?
    let avatarUrl: String?

    var avatarURL: URL? { URL.huddlzMedia(avatarUrl) }
}

struct AccountSession: Decodable {
    let token: String
    let user: AccountUser
}

struct AccountClient {
    let baseURL: URL
    private let fetch: (URLRequest) async throws -> (Data, URLResponse)

    init(
        baseURL: URL = ServerConfiguration.baseURL,
        fetch: ((URLRequest) async throws -> (Data, URLResponse))? = nil
    ) {
        self.baseURL = baseURL
        if let fetch {
            self.fetch = fetch
        } else {
            #if DEBUG
            if let service = UITestHTTPService.shared {
                self.fetch = { try await service.respond(to: $0) }
                return
            }
            #endif
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpShouldSetCookies = false
            configuration.timeoutIntervalForRequest = 30
            let session = URLSession(configuration: configuration, delegate: AccountRedirectPolicy(), delegateQueue: nil)
            self.fetch = { try await session.data(for: $0) }
        }
    }

    func signIn(email: String, password: String) async throws -> AccountSession {
        struct Credentials: Encodable { let email: String; let password: String }
        var request = URLRequest(url: baseURL.appending(path: "api/auth/sign_in"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(Credentials(email: email, password: password))
        let data = try await send(request)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let session = try decoder.decode(AccountSession.self, from: data)
        guard !session.token.isEmpty else { throw AccountError.unavailable }
        return session
    }

    func register(displayName: String, email: String, password: String, confirmation: String, legalAcceptance: Bool) async throws -> AccountSession {
        struct Registration: Encodable {
            let display_name: String
            let email: String
            let password: String
            let password_confirmation: String
            let legal_acceptance: Bool
        }
        var request = URLRequest(url: baseURL.appending(path: "api/auth/register"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(Registration(
            display_name: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password, password_confirmation: confirmation, legal_acceptance: legalAcceptance))
        let data = try await send(request)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let session = try decoder.decode(AccountSession.self, from: data)
        guard !session.token.isEmpty else { throw AccountError.unavailable }
        return session
    }

    private func mutate<Input: Encodable, Output: Decodable>(
        _ query: String, userID: String, token: String, input: Input
    ) async throws -> Output {
        var request = URLRequest(url: baseURL.appending(path: "gql"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(Mutation(query: query, variables: .init(id: userID, input: input)))
        return try JSONDecoder().decode(Output.self, from: await send(request))
    }

    private struct Mutation<Input: Encodable>: Encodable {
        struct Variables: Encodable { let id: String; let input: Input }
        let query: String
        let variables: Variables
    }

    func saveDisplayName(userID: String, token: String, name: String) async throws -> String {
        struct Document: Decodable {
            struct Payload: Decodable {
                struct Update: Decodable {
                    struct User: Decodable { let id: String; let displayName: String }
                    let result: User?
                    let errors: [Problem]
                }
                let updateDisplayName: Update?
            }
            struct Problem: Decodable {}
            let data: Payload?
            let errors: [Problem]?
        }
        let document: Document = try await mutate("""
            mutation SaveDisplayName($id: ID!, $input: UpdateDisplayNameInput!) {
              updateDisplayName(id: $id, input: $input) {
                result { id displayName }
                errors { __typename }
              }
            }
            """, userID: userID, token: token, input: ["displayName": name])
        guard document.errors?.isEmpty != false, let update = document.data?.updateDisplayName,
              update.errors.isEmpty, let result = update.result, result.id == userID,
              !result.displayName.isEmpty else { throw AccountError.unavailable }
        return result.displayName
    }

    func saveHomeLocation(userID: String, token: String, place: DiscoveryPlace) async throws {
        guard let timeZone = place.timeZone, TimeZone(identifier: timeZone) != nil else {
            throw AccountError.unavailable
        }
        struct Input: Encodable {
            let homeLocation: String
            let homeLatitude: Double
            let homeLongitude: Double
            let homeTimeZone: String
        }
        struct Problem: Decodable {}
        struct Document: Decodable {
            struct Payload: Decodable {
                struct Update: Decodable {
                    struct User: Decodable { let id: String; let homeLocation: String? }
                    let result: User?
                    let errors: [Problem]
                }
                let updateHomeLocation: Update?
            }
            let data: Payload?
            let errors: [Problem]?
        }
        let document: Document = try await mutate("""
            mutation SaveHomeLocation($id: ID!, $input: UpdateHomeLocationInput!) {
              updateHomeLocation(id: $id, input: $input) {
                result { id homeLocation }
                errors { __typename }
              }
            }
            """,
            userID: userID, token: token, input: Input(homeLocation: place.name,
                homeLatitude: place.latitude, homeLongitude: place.longitude, homeTimeZone: timeZone))
        guard document.errors?.isEmpty != false,
              let update = document.data?.updateHomeLocation, update.errors.isEmpty,
              update.result?.id == userID, update.result?.homeLocation == place.name else {
            throw AccountError.unavailable
        }
    }

    func requestPasswordReset(email: String) async throws {
        struct ResetRequest: Encodable { let email: String }
        var request = URLRequest(url: baseURL.appending(path: "api/auth/password_reset"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(ResetRequest(email: email.trimmingCharacters(in: .whitespacesAndNewlines)))
        _ = try await send(request)
    }

    func currentUser(token: String) async throws -> AccountUser {
        struct Document: Decodable { let user: AccountUser }
        var request = URLRequest(url: baseURL.appending(path: "api/auth/me"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Document.self, from: data).user
    }

    func searchDefaults(token: String, userID: String) async throws -> ProfileSearchDefaults {
        struct Profile: Decodable {
            let id: String
            let searchDefaults: ProfileSearchDefaults
        }
        var request = URLRequest(url: baseURL.appending(path: "api/json/profile"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let profile = try decoder.decode(Profile.self, from: data)
        guard profile.id == userID else { throw AccountError.unavailable }
        return profile.searchDefaults
    }

    func attendance(huddlID: String, token: String) async throws -> AttendanceState {
        struct Document: Decodable {
            struct Resource: Decodable {
                struct Attributes: Decodable { let attendanceState: AttendanceState }
                let id: String
                let attributes: Attributes
            }
            let data: Resource
        }
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz").appending(component: huddlID), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "fields[huddl]", value: "attendance_state")]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let document = try decoder.decode(Document.self, from: await send(request))
        guard document.data.id == huddlID else { throw AccountError.unavailable }
        return document.data.attributes.attendanceState
    }

    func changeAttendance(huddlID: String, action: RSVPAction, token: String) async throws -> AttendanceState {
        struct Document: Decodable {
            struct Resource: Decodable {
                struct Attributes: Decodable { let attendanceState: AttendanceState }
                let id: String
                let attributes: Attributes
            }
            let data: Resource
        }
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz")
            .appending(component: huddlID).appending(component: action.rawValue), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "fields[huddl]", value: "attendance_state")]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": ["type": "huddl", "id": huddlID, "attributes": [:]]])
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let (data, response) = try await fetch(request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw AccountError.unavailable }
        switch response.statusCode {
        case 200..<300: break
        case 401: throw AccountError.unauthorized
        case 403, 404: throw RSVPError(message: "This huddl isn’t accepting RSVP changes.")
        case 400, 422:
            struct Errors: Decodable {
                struct Detail: Decodable { let detail: String?; let message: String? }
                let errors: [Detail]
            }
            let messages = (try? JSONDecoder().decode(Errors.self, from: data))?.errors.compactMap {
                ($0.detail ?? $0.message)?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let readable = messages.flatMap { messages in
                !messages.isEmpty && messages.allSatisfy {
                    !$0.isEmpty && $0.count <= 240 && $0.rangeOfCharacter(from: .controlCharacters) == nil
                } ? messages.joined(separator: "\n") : nil
            }
            throw RSVPError(message: readable ?? "This huddl isn’t accepting RSVP changes.")
        case 429: throw RSVPError(message: "Too many attempts. Please wait a moment and try again.")
        default: throw AccountError.unavailable
        }
        let document = try decoder.decode(Document.self, from: data)
        guard document.data.id == huddlID else { throw AccountError.unavailable }
        return document.data.attributes.attendanceState
    }

    func joiningLink(huddlID: String, token: String) async throws -> URL? {
        struct Document: Decodable {
            struct Resource: Decodable {
                struct Attributes: Decodable { let visibleVirtualLink: String? }
                let id: String
                let attributes: Attributes
            }
            let data: Resource
        }
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz").appending(component: huddlID), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "fields[huddl]", value: "visible_virtual_link")]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let document = try decoder.decode(Document.self, from: await send(request))
        guard document.data.id == huddlID else { throw AccountError.unavailable }
        guard let value = document.data.attributes.visibleVirtualLink,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard let url = URL(string: value),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, !host.isEmpty else { throw AccountError.unavailable }
        return url
    }

    func attendances(huddlIDs: Set<String>, token: String) async throws -> [String: AttendanceState] {
        struct Document: Decodable {
            struct Resource: Decodable {
                struct Attributes: Decodable { let attendanceState: AttendanceState? }
                let id: String
                let attributes: Attributes
            }
            let data: [Resource]
        }
        var states: [String: AttendanceState] = [:]
        let ids = huddlIDs.sorted()
        for start in stride(from: 0, to: ids.count, by: 20) {
            let batch = ids[start..<min(start + 20, ids.count)]
            var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz"), resolvingAgainstBaseURL: false)!
            components.queryItems = [URLQueryItem(name: "fields[huddl]", value: "attendance_state"),
                                     URLQueryItem(name: "date_filter", value: "all"),
                                     URLQueryItem(name: "page[limit]", value: "20")]
                + batch.map { URLQueryItem(name: "filter[id][in][]", value: $0) }
            var request = URLRequest(url: components.url!)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let document = try decoder.decode(Document.self, from: await send(request))
            for resource in document.data where batch.contains(resource.id) {
                states[resource.id] = resource.attributes.attendanceState
            }
        }
        return states
    }

    /// Upcoming huddlz the member is going to or waitlisted for, soonest first.
    func agenda(token: String) async throws -> [AgendaEntry] {
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz/upcoming"), resolvingAgainstBaseURL: false)!
        components.queryItems = ["confirmed", "waitlisted"].map { URLQueryItem(name: "filter[attendance_state][in][]", value: $0) }
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        struct Document: Decodable { let data: [AgendaEntry] }
        return try JSONDecoder.huddlz.decode(Document.self, from: data).data.filter { $0.attendance != .none }
    }

    func membership(groupID: String, token: String) async throws -> GroupMembershipStore.State {
        struct Document: Decodable {
            struct Row: Decodable {
                struct Attributes: Decodable { let ownedByMe: Bool }
                let id: String
                let attributes: Attributes
            }
            let data: [Row]
        }
        var components = URLComponents(url: groupsURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "filter[id][eq]", value: groupID),
                                 URLQueryItem(name: "fields[group]", value: "owned_by_me")]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let rows = try JSONDecoder.huddlz.decode(Document.self, from: await send(request)).data
        guard let group = rows.first else { return .nonmember }
        guard group.id == groupID else { throw AccountError.unavailable }
        return group.attributes.ownedByMe ? .owner : .member
    }

    func joinGroup(_ id: String, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "api/json/group_members/join"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "data": ["type": "group_member", "attributes": ["group_id": id]]
        ])
        _ = try await send(request)
    }

    func leaveGroup(_ id: String, token: String) async throws {
        // The API omits group and user IDs on membership rows. Only one row belongs to both lists.
        let base = baseURL.appending(path: "api/json/group_members")
        func memberships(at url: URL) async throws -> Set<String> {
            struct Rows: Decodable {
                struct Row: Decodable { let id: String }
                let data: [Row]
            }
            var request = URLRequest(url: url)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
            return Set(try JSONDecoder().decode(Rows.self, from: await send(request)).data.map(\.id))
        }
        let mine = try await memberships(at: base.appending(component: "mine"))
        let group = try await memberships(at: base.appending(component: "by_group")
            .appending(queryItems: [URLQueryItem(name: "group_id", value: id)]))
        let shared = mine.intersection(group)
        guard shared.count == 1, let row = shared.first, !row.isEmpty else { throw AccountError.unavailable }
        var request = URLRequest(url: base.appending(component: row))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        _ = try await send(request)
    }

    func groups(token: String) async throws -> GroupsPage {
        var components = URLComponents(url: groupsURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "page[limit]", value: "20")]
        return try await groupsPage(at: components.url!, token: token)
    }

    /// Follows only the API's own next link for the member's groups, never another route or host.
    func groupsPage(at url: URL, token: String) async throws -> GroupsPage {
        let base = groupsURL
        guard url.scheme == base.scheme, url.host == base.host, url.port == base.port,
              url.path == base.path, url.user == nil, url.password == nil else { throw AccountError.unavailable }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        let document = try JSONDecoder.huddlz.decode(GroupsDocument.self, from: data)
        return GroupsPage(groups: document.data, next: document.links?.next)
    }

    private var groupsURL: URL { baseURL.appending(path: "api/json/groups/mine") }

    /// Whether the signed-in person organized this huddl or owns this group; nobody reports or blocks themselves.
    func isOwn(_ subject: ModerationSubject, token: String) async throws -> Bool {
        struct Document: Decodable {
            struct Resource: Decodable {
                struct Attributes: Decodable { let organizedByMe: Bool?; let ownedByMe: Bool? }
                let id: String
                let attributes: Attributes
            }
            let data: Resource
        }
        let collection, type, field: String
        switch subject {
        case .huddl: (collection, type, field) = ("huddlz", "huddl", "organized_by_me")
        case .group: (collection, type, field) = ("groups", "group", "owned_by_me")
        }
        var components = URLComponents(url: baseURL.appending(path: "api/json")
            .appending(component: collection).appending(component: subject.id), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "fields[\(type)]", value: field)]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let document = try decoder.decode(Document.self, from: await send(request))
        guard document.data.id == subject.id else { throw AccountError.unavailable }
        switch subject {
        case .huddl: return document.data.attributes.organizedByMe ?? false
        case .group: return document.data.attributes.ownedByMe ?? false
        }
    }

    /// Asks huddlz staff to review whoever organizes the huddl or owns the group. The request names the page, never an account.
    func report(_ subject: ModerationSubject, reason: ReportReason, details: String, token: String) async throws {
        var input = [subject.idKey: subject.id, "reason": reason.rawValue]
        let details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        if !details.isEmpty { input["details"] = details }
        // This endpoint takes its inputs directly under "data".
        try await moderate(path: "account_reports/\(subject.route)", body: ["data": input], token: token,
                           refused: "We couldn’t accept your report. If you haven’t confirmed your email address, confirm it and try again.")
    }

    /// Hides huddlz organized by the huddl's organizer or the group's owner from this person's searches and group pages.
    func block(_ subject: ModerationSubject, token: String) async throws {
        try await moderate(path: "blocks/\(subject.route)",
                           body: ["data": ["type": "user_block", "attributes": [subject.idKey: subject.id]]],
                           token: token, refused: subject.blockRefused)
    }

    /// The people this person has blocked, most recent first.
    func blockedPeople(token: String) async throws -> [BlockedPerson] {
        var request = URLRequest(url: baseURL.appending(path: "api/json/blocks"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        struct Document: Decodable {
            struct Resource: Decodable {
                struct Attributes: Decodable { let blockedUserName: String? }
                let id: String
                let attributes: Attributes
            }
            let data: [Resource]
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Document.self, from: await send(request)).data.map {
            BlockedPerson(id: $0.id, name: $0.attributes.blockedUserName ?? "Someone you blocked")
        }
    }

    func unblock(_ person: BlockedPerson, token: String) async throws {
        try await delete("api/json/blocks", id: person.id, token: token)
    }

    /// Deletes one resource. One already deleted elsewhere is as gone as one deleted here.
    private func delete(_ path: String, id: String, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: path).appending(component: id))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let (_, response) = try await fetch(request)
        try Task.checkCancellation()
        switch (response as? HTTPURLResponse)?.statusCode {
        case .some(200..<300), 404: return
        case 401: throw AccountError.unauthorized
        default: throw AccountError.unavailable
        }
    }

    /// Which of Apple’s two services gave out the token. Debug builds are signed for its sandbox;
    /// TestFlight and the App Store ship Release builds, signed for production.
    private static let pushEnvironment: String = {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }()

    /// Sends this person’s notifications to this phone. Returns the server’s name for the phone.
    func registerPhone(deviceToken: String, token: String) async throws -> String {
        struct Document: Decodable {
            struct Resource: Decodable { let id: String }
            let data: Resource
        }
        var request = URLRequest(url: baseURL.appending(path: "api/json/push_devices"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Content-Type")
        let phone = ["platform": "ios", "token": deviceToken, "environment": Self.pushEnvironment]
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": ["type": "push_device", "attributes": phone]])
        return try JSONDecoder().decode(Document.self, from: await send(request)).data.id
    }

    func removePhone(_ id: String, token: String) async throws {
        try await delete("api/json/push_devices", id: id, token: token)
    }

    func notificationKinds(token: String) async throws -> NotificationKinds {
        var request = URLRequest(url: baseURL.appending(path: "api/json/push_settings"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(NotificationKinds.self, from: await send(request))
    }

    func setNotificationKind(_ key: String, enabled: Bool, token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "api/json/push_settings"))
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": ["preferences": [key: enabled]]])
        _ = try await send(request)
    }

    /// Sends a report or block and turns a refusal into words the person can act on.
    private func moderate(path: String, body: [String: Any], token: String, refused: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "api/json").appending(path: path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await fetch(request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw AccountError.unavailable }
        switch response.statusCode {
        case 200..<300: return
        case 401: throw AccountError.unauthorized
        case 403, 404: throw ModerationError(message: refused)
        case 400, 422:
            struct Errors: Decodable {
                struct Detail: Decodable { let detail: String? }
                let errors: [Detail]
            }
            // The server says why in a sentence, such as "You organize this huddl."
            let message = (try? JSONDecoder().decode(Errors.self, from: data))?.errors
                .compactMap { $0.detail?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty && $0.count <= 240 && $0.rangeOfCharacter(from: .controlCharacters) == nil }
            throw ModerationError(message: message ?? refused)
        case 429: throw ModerationError(message: "Too many attempts. Please wait a moment and try again.")
        default: throw AccountError.unavailable
        }
    }

    func signOut(token: String) async throws {
        var request = URLRequest(url: baseURL.appending(path: "api/auth/sign_out"))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        _ = try await send(request)
    }

    /// Deletes the signed-in account after the server checks the password.
    func deleteAccount(token: String, password: String) async throws {
        struct Confirmation: Encodable { let password: String }
        var request = URLRequest(url: baseURL.appending(path: "api/auth/account"))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(Confirmation(password: password))
        let (data, response) = try await fetch(request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw AccountError.unavailable }
        switch response.statusCode {
        case 200..<300: return
        case 401: throw AccountError.unauthorized
        case 422:
            struct Errors: Decodable {
                struct Detail: Decodable { let message: String }
                let errors: [Detail]
            }
            let message = (try? JSONDecoder().decode(Errors.self, from: data))?.errors.first?.message
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let readable = message.flatMap {
                !$0.isEmpty && $0.count <= 240 && $0.rangeOfCharacter(from: .controlCharacters) == nil ? $0 : nil
            }
            throw AccountDeletionError(message: readable ?? "Couldn’t delete your account. Check your password and try again.")
        case 429: throw AccountError.rateLimited
        default: throw AccountError.unavailable
        }
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await fetch(request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw AccountError.unavailable }
        switch response.statusCode {
        case 200..<300: return data
        case 401: throw AccountError.unauthorized
        case 422:
            struct ValidationErrors: Decodable {
                struct Detail: Decodable {
                    let field: String?
                    let message: String
                }
                let errors: [Detail]
            }
            let errors = (try? JSONDecoder().decode(ValidationErrors.self, from: data))?.errors
            // Password errors can include the submitted value. Never display them verbatim.
            let fields = Set(errors?.compactMap(\.field) ?? [])
            if fields.contains("password_confirmation") {
                throw AccountError.invalidRegistration(fields.contains("password")
                    ? "Enter the same password of at least 8 characters in both fields."
                    : "The passwords don’t match. Enter the same password in both fields.")
            }
            let messages = fields.contains("password") ? nil : errors?.map {
                $0.message.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            // The API currently sometimes returns multiline exception descriptions.
            // Keep those out of the UI while allowing concise validation messages.
            let readable = messages.flatMap { messages in
                !messages.isEmpty && messages.allSatisfy {
                    !$0.isEmpty && $0.count <= 240 && $0.rangeOfCharacter(from: .controlCharacters) == nil
                } ? messages.joined(separator: "\n") : nil
            }
            throw AccountError.invalidRegistration(readable ?? "Couldn’t create your account. Check your details and try again.")
        case 429: throw AccountError.rateLimited
        default: throw AccountError.unavailable
        }
    }
}

struct GroupsDocument: Decodable {
    let data: [HostingGroup]
    let links: Links?
    struct Links: Decodable { let next: URL? }
}

struct GroupsPage {
    let groups: [HostingGroup]
    let next: URL?
}

enum AccountError: Error {
    case unauthorized, rateLimited, unavailable
    case invalidRegistration(String)
}

// Credentials and bearer tokens must never follow redirects to another endpoint.
final class AccountRedirectPolicy: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum RSVPAction: String {
    case reserve = "rsvp"
    case waitlist = "join_waitlist"
    case cancel = "cancel_rsvp"
}

struct AccountDeletionError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct RSVPError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
