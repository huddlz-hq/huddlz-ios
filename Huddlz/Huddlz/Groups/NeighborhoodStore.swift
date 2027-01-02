import Foundation
import Observation

/// What each group has coming up soonest, so its house can turn the lights on.
@MainActor
@Observable
final class NeighborhoodStore {
    private(set) var next: [String: Huddl] = [:]
    /// Whether every upcoming huddl was seen, so a group without one is truly quiet.
    private(set) var knowsEveryone = false
    private let client: DiscoveryClient
    private var revision = UUID()

    init(client: DiscoveryClient? = nil) { self.client = client ?? DiscoveryClient() }

    func load(token: String? = nil) async {
        let request = UUID()
        revision = request
        guard let page = try? await client.search(DiscoveryQuery(), limit: 50, token: token),
              request == revision, !Task.isCancelled else { return }
        next = Dictionary(page.huddlz.compactMap { huddl in
            huddl.relationships?.group?.data.map { ($0.id, huddl) }
        }, uniquingKeysWith: { $0.attributes.startsAt <= $1.attributes.startsAt ? $0 : $1 })
        knowsEveryone = page.next == nil
    }
}
