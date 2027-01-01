import Foundation

/// What the crowd on Discover is doing, and the words over it.
struct DiscoverStage: Equatable {
    /// What someone is looking for, as far as they have typed.
    var words = ""
    /// Where they are looking, when it isn’t everywhere.
    var place: DiscoveryPlace?
    var isLooking = false
    /// Whether a day or type filter could be hiding something.
    var isNarrowed = false
    /// How many huddlz match, once known.
    var found: Int?
    /// What the huddlz on the page are about, for the crowd to act out.
    var kinds: [PlazaKind] = []
    /// Counts up while nothing changes, so the crowd moves on to the next thing.
    var beat = 0

    /// The search, short enough for a headline.
    private var brief: String {
        guard words.count > 24 else { return words }
        var short = ""
        for word in words.split(separator: " ") {
            guard short.count + word.count < 18 else { break }
            short += short.isEmpty ? "\(word)" : " \(word)"
        }
        return (short.isEmpty ? String(words.prefix(18)) : short) + "…"
    }

    var headline: String {
        guard !words.isEmpty else {
            // The crowd spells which place.
            if found == 0, !isLooking, isNarrowed { return "Nothing with these filters." }
            guard place != nil else { return "What are you into?" }
            return found == 0 && !isLooking ? "Nothing nearby yet." : "What’s on nearby?"
        }
        guard !isLooking, let found else { return "Looking for “\(brief)”" }
        switch found {
        case 0: return isNarrowed || place != nil ? "No “\(brief)” with these filters." : "No “\(brief)” huddlz yet."
        case 1: return "One huddl for “\(brief)”"
        default: return "\(found.formatted()) huddlz for “\(brief)”"
        }
    }

    var show: Plaza.Show {
        if !words.isEmpty {
            // Spell it first. Then do it, or stand there alone until somebody comes over.
            guard beat > 0, !isLooking, let found else { return .word(words) }
            return found == 0 ? .alone : .scene(act ?? .chat, people: 24)
        }
        if place != nil, found == 0, !isLooking, beat > 0 { return .alone }
        guard beat % 2 == 1, !kinds.isEmpty else { return .word(place?.sign ?? "huddlz") }
        let kind = kinds[beat / 2 % kinds.count]
        return .scene(kind, people: min(30, max(18, kind.usualCrowd)))
    }

    /// The scene for someone who can’t see it.
    var spoken: String {
        switch show {
        case .word(let text): "A crowd of people spelling “\(text)”"
        case .scene(let kind, _): "A crowd of people \(kind.spoken)"
        case .alone: "You, on your own, until people come over"
        }
    }

    private var act: PlazaKind? { PlazaKind.about(words) ?? kinds.first }

    /// The different things a list of huddlz is about, in the order they come up.
    static func kinds(of huddlz: [Huddl]) -> [PlazaKind] {
        var seen: Set<PlazaKind> = []
        return huddlz.compactMap { PlazaKind.about($0.title, group: $0.hostName ?? "") }.filter { seen.insert($0).inserted }
    }
}
