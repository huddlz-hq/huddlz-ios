import Foundation
import Observation

/// Someone who is going to a huddl.
struct Attendee: Decodable, Identifiable, Hashable {
    let id: String
    let attributes: Attributes

    struct Attributes: Decodable, Hashable {
        let displayName: String?
        let pictureUrl: String?
        let waitlistedAt: Date?
    }

    var name: String {
        let name = attributes.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Someone" : name
    }

    var pictureURL: URL? { URL.huddlzMedia(attributes.pictureUrl) }
}

/// Who is going, for someone who is going too. Everyone else sees nobody.
@MainActor
@Observable
final class AttendeesStore {
    private(set) var people: [Attendee] = []
    private var revision = UUID()

    /// "Ana, Ben and 3 more": the first names, then a count.
    var summary: String? {
        let names = people.map { String($0.name.split(separator: " ").first ?? "Someone") }
        switch names.count {
        case 0: return nil
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        case 3: return "\(names[0]), \(names[1]) and \(names[2])"
        default: return "\(names[0]), \(names[1]) and \(names.count - 2) more"
        }
    }

    func load(huddlID: String, account: AccountStore) async {
        let request = UUID()
        revision = request
        guard account.user != nil else { people = []; return }
        let found = try? await account.attendees(huddlID: huddlID)
        guard request == revision, !Task.isCancelled else { return }
        people = found ?? []
    }
}
