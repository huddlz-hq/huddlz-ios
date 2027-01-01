import Foundation

struct Huddl: Identifiable, Decodable, Hashable, Sendable {
    let id: String
    let attributes: Attributes
    let relationships: Relationships?
    var hostName: String?
    var hostSlug: String?

    struct Relationships: Decodable, Hashable, Sendable {
        let group: Group?
        struct Group: Decodable, Hashable, Sendable {
            let data: ResourceIdentifier?
        }
        struct ResourceIdentifier: Decodable, Hashable, Sendable {
            let type: String
            let id: String
        }
    }

    struct Attributes: Decodable, Hashable, Sendable {
        let title: String
        let description: String?
        let startsAt: Date
        let endsAt: Date
        let timeZone: String
        let eventType: EventType
        let physicalLocation: String?
        let thumbnailUrl: String?
        let imageUrl: String?
        let status: String
        let cancellationReason: String?
    }

    var title: String { attributes.title }

    var imageURL: URL? {
        URL.huddlzMedia(attributes.imageUrl ?? attributes.thumbnailUrl)
    }

    var location: String {
        if let location = attributes.physicalLocation, !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return location
        }
        return attributes.eventType == .virtual ? "Online" : "Location to be announced"
    }

    /// The venue's name, the part of the address before its first comma, for rows too narrow for the whole address.
    var venueName: String {
        location.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? location
    }

    /// The address to show on a map; online huddlz and unannounced places have none.
    var mapAddress: String? {
        guard attributes.eventType != .virtual,
              let address = attributes.physicalLocation?.trimmingCharacters(in: .whitespacesAndNewlines),
              !address.isEmpty else { return nil }
        return address
    }

    /// Whether people are there right now.
    func isLive(at now: Date = .now) -> Bool {
        attributes.startsAt <= now && now < attributes.endsAt && ["upcoming", "in_progress"].contains(attributes.status)
    }

    var timeZone: TimeZone { TimeZone(identifier: attributes.timeZone) ?? .gmt }

    /// The huddl's page on huddlz.com, which lives under its group; unknown until the group's slug loads.
    var webURL: URL? {
        guard let hostSlug, !hostSlug.isEmpty else { return nil }
        return URL(string: "https://huddlz.com/groups")?.appending(components: hostSlug, "huddlz", id)
    }

    /// The zone's everyday name, such as "Central Time", only when it differs from the person's own.
    var zoneName: String? { zoneName(comparedWith: .current) }

    func zoneName(comparedWith local: TimeZone, locale: Locale = .current) -> String? {
        let name = timeZone.localizedName(for: .generic, locale: locale)
        return name == local.localizedName(for: .generic, locale: locale) ? nil : name
    }

    var timeZoneLabel: String {
        timeZone.abbreviation(for: attributes.startsAt) ?? attributes.timeZone
    }

    /// The weekday and start time in the huddl's zone, such as "Thu 9:00 AM"; cards show the date separately.
    var startTime: String {
        attributes.startsAt.formatted(zoned.weekday(.abbreviated).hour().minute())
    }

    /// The start time alone in the huddl's zone, such as "9:00 AM", for rows already under a day heading.
    var startClock: String {
        attributes.startsAt.formatted(zoned.hour().minute())
    }

    /// "9:00 AM CDT", or "Until 11:00 AM CDT" once it has started.
    func clock(at now: Date = .now) -> String {
        isLive(at: now) ? "Until \(endClock)" : "\(startClock) \(timeZoneLabel)"
    }

    /// "11:00 AM CDT".
    var endClock: String { "\(attributes.endsAt.formatted(zoned.hour().minute())) \(timeZoneLabel)" }

    /// The start day in the huddl's zone, such as "Thursday, September 10".
    var dayTitle: String {
        attributes.startsAt.formatted(zoned.weekday(.wide).month(.wide).day())
    }

    /// The start and end times in the huddl's zone; an end on a later day names that day.
    var timeRange: String {
        let start = startClock
        let sameDay = dayKey(attributes.startsAt) == dayKey(attributes.endsAt)
        let end = sameDay
            ? attributes.endsAt.formatted(zoned.hour().minute())
            : attributes.endsAt.formatted(zoned.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        if timeZone.secondsFromGMT(for: attributes.startsAt) != timeZone.secondsFromGMT(for: attributes.endsAt) {
            let endZone = timeZone.abbreviation(for: attributes.endsAt) ?? attributes.timeZone
            return "\(start) \(timeZoneLabel) – \(end) \(endZone)"
        }
        return "\(start) – \(end) \(timeZoneLabel)"
    }

    private var zoned: Date.FormatStyle {
        var style = Date.FormatStyle()
        style.timeZone = timeZone
        return style
    }

    private func dayKey(_ date: Date) -> String {
        date.formatted(zoned.year().month().day())
    }
}

enum EventType: String, Decodable, CaseIterable, Identifiable, Sendable {
    case inPerson = "in_person"
    case virtual
    case hybrid

    var id: Self { self }
    var title: String {
        switch self {
        case .inPerson: "In person"
        case .virtual: "Online"
        case .hybrid: "Hybrid"
        }
    }
    var symbol: String {
        switch self {
        case .inPerson: "person.2.fill"
        case .virtual: "video.fill"
        case .hybrid: "globe"
        }
    }
}

extension URL {
    /// Accepts only http(s) URLs with a host, matching the web media links Huddlz serves.
    static func huddlzMedia(_ raw: String?) -> URL? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: text),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}

enum DiscoveryDates: String, CaseIterable, Identifiable, Sendable {
    case upcoming
    case thisWeek = "this_week"
    case thisMonth = "this_month"

    var id: Self { self }
    var title: String {
        switch self {
        case .upcoming: "Any day"
        case .thisWeek: "This week"
        case .thisMonth: "This month"
        }
    }
}

struct DiscoveryQuery: Equatable, Sendable {
    var text = ""
    var dates = DiscoveryDates.upcoming
    var eventType: EventType?
    var timeZone = TimeZone.current.identifier
    var place: DiscoveryPlace?
    var distanceMiles = 25

    /// What to change when nothing matches. Only what could be hiding something.
    var advice: String {
        var ideas: [String] = []
        if !text.isEmpty { ideas.append("another search") }
        if dates != .upcoming { ideas.append("any day") }
        if eventType != nil { ideas.append("any type") }
        // Online huddlz come up however far away they are.
        if place != nil, eventType != .virtual { ideas.append("a wider distance") }
        return ideas.isEmpty ? "Check back soon." : "Try \(ideas.formatted(.list(type: .or)))."
    }
}

struct DiscoveryPlace: Equatable, Hashable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double
    let timeZone: String?

    static let currentLocationName = "Current location"
    private var isHere: Bool { name == Self.currentLocationName }
    /// “Austin, TX”: a filter has no room for the country.
    var chipName: String { name.split(separator: ",").prefix(2).joined(separator: ",") }
    /// What the crowd spells for it: “Austin” for “Austin, TX, United States”.
    var sign: String { isHere ? "near you" : String(name.prefix { $0 != "," }) }
}

extension JSONDecoder {
    /// Decodes API huddl documents: snake_case keys and ISO 8601 dates with or without fractions.
    static var huddlz: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid event date"))
        }
        return decoder
    }
}
