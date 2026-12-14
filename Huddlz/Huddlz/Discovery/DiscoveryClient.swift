import Foundation

struct DiscoveryPage {
    let huddlz: [Huddl]
    let next: URL?
}

struct DiscoveryClient {
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration, delegate: AccountRedirectPolicy(), delegateQueue: nil)
    }()

    private let baseURL: URL
    private let fetch: (URLRequest) async throws -> (Data, URLResponse)

    init(
        baseURL: URL = URL(string: "https://huddlz.com")!,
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
            let session = Self.sharedSession
            self.fetch = { try await session.data(for: $0) }
        }
    }

    /// A signed-in search passes the session token, so the server leaves out huddlz from blocked organizers.
    func search(_ query: DiscoveryQuery, token: String? = nil) async throws -> DiscoveryPage {
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "date_filter", value: query.dates.rawValue),
            URLQueryItem(name: "search_time_zone", value: query.place?.timeZone ?? query.timeZone),
            URLQueryItem(name: "page[limit]", value: "20")
        ]
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { components.queryItems?.append(URLQueryItem(name: "query", value: text)) }
        if let type = query.eventType { components.queryItems?.append(URLQueryItem(name: "event_type", value: type.rawValue)) }
        if let place = query.place {
            components.queryItems?.append(contentsOf: [
                URLQueryItem(name: "search_latitude", value: String(place.latitude)),
                URLQueryItem(name: "search_longitude", value: String(place.longitude)),
                URLQueryItem(name: "distance_miles", value: String(query.distanceMiles))
            ])
        }
        return try await page(at: components.url!, token: token)
    }

    func page(at url: URL, token: String? = nil) async throws -> DiscoveryPage {
        guard url.scheme == baseURL.scheme, url.host == baseURL.host, url.port == baseURL.port,
              url.path == baseURL.appending(path: "api/json/huddlz").path,
              url.user == nil, url.password == nil else { throw DiscoveryError.invalidResponse }
        let document: PageDocument = try await get(url, token: token)
        return DiscoveryPage(huddlz: document.data, next: document.links?.next)
    }

    func detail(id: Huddl.ID, token: String? = nil) async throws -> Huddl {
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz").appending(component: id), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "include", value: "group"),
            URLQueryItem(name: "fields[group]", value: "name,slug")
        ]
        let document: DetailDocument = try await get(components.url!, token: token)
        var huddl = document.data
        if let host = huddl.relationships?.group?.data, host.type == "group" {
            let group = document.included?.first { $0.type == host.type && $0.id == host.id }?.attributes
            huddl.hostName = group?.name
            huddl.hostSlug = group?.slug
        }
        return huddl
    }

    func searchGroups(_ text: String) async throws -> GroupsPage {
        var components = URLComponents(url: baseURL.appending(path: "api/json/groups/search"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "page[limit]", value: "20")]
        let search = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !search.isEmpty { components.queryItems?.append(URLQueryItem(name: "search", value: search)) }
        return try await publicGroupsPage(at: components.url!)
    }

    func publicGroupsPage(at url: URL) async throws -> GroupsPage {
        guard url.scheme == baseURL.scheme, url.host == baseURL.host, url.port == baseURL.port,
              url.path == baseURL.appending(path: "api/json/groups/search").path,
              url.user == nil, url.password == nil else { throw DiscoveryError.invalidResponse }
        let document: GroupsDocument = try await get(url, token: nil)
        return GroupsPage(groups: document.data, next: document.links?.next)
    }

    func group(id: String, token: String? = nil) async throws -> HostingGroup {
        let document: GroupDocument = try await get(baseURL.appending(path: "api/json/groups").appending(component: id), token: token)
        return document.data
    }

    func groupHuddlz(id: String, token: String? = nil) async throws -> DiscoveryPage {
        var components = URLComponents(url: baseURL.appending(path: "api/json/huddlz/by_group"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "group_id", value: id), URLQueryItem(name: "page[limit]", value: "20")]
        return try await groupPage(at: components.url!, id: id, token: token)
    }

    func groupPage(at url: URL, id: String, token: String? = nil) async throws -> DiscoveryPage {
        let parameters = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard url.scheme == baseURL.scheme, url.host == baseURL.host, url.port == baseURL.port,
              url.path == baseURL.appending(path: "api/json/huddlz/by_group").path,
              url.user == nil, url.password == nil,
              parameters.filter({ $0.name == "group_id" }).map(\.value) == [id] else {
            throw DiscoveryError.invalidResponse
        }
        let document: PageDocument = try await get(url, token: token)
        return DiscoveryPage(huddlz: document.data, next: document.links?.next)
    }

    private struct GroupDocument: Decodable { let data: HostingGroup }

    private func get<Value: Decodable>(_ url: URL, token: String? = nil) async throws -> Value {
        var request = URLRequest(url: url)
        request.setValue("application/vnd.api+json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await fetch(request)
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw DiscoveryError.invalidResponse }
        // An expired session still browses, just as a visitor would.
        if response.statusCode == 401, token != nil {
            do { return try await get(url) }
            catch DiscoveryError.notFound { throw DiscoveryError.notFound }
            catch is CancellationError { throw CancellationError() }
            catch { throw DiscoveryError.forbidden }
        }
        guard (200..<300).contains(response.statusCode) else {
            if response.statusCode == 404 { throw DiscoveryError.notFound }
            if response.statusCode == 403 { throw DiscoveryError.forbidden }
            throw DiscoveryError.unavailable
        }
        let decoder = JSONDecoder.huddlz
        do { return try decoder.decode(Value.self, from: data) }
        catch { throw DiscoveryError.invalidResponse }
    }

    private struct PageDocument: Decodable {
        let data: [Huddl]
        let links: Links?
        struct Links: Decodable { let next: URL? }
    }
    private struct DetailDocument: Decodable {
        let data: Huddl
        let included: [IncludedResource]?

        struct IncludedResource: Decodable {
            let type: String
            let id: String
            let attributes: Attributes?
            struct Attributes: Decodable { let name: String?; let slug: String? }
        }
    }
}

enum DiscoveryError: LocalizedError {
    case notFound, forbidden, unavailable, invalidResponse

    var errorDescription: String? {
        switch self {
        case .notFound: "This huddl is no longer available."
        case .forbidden, .unavailable: "Huddlz couldn’t load right now. Please try again."
        case .invalidResponse: "We couldn’t read the huddl information. Please try again."
        }
    }
}
