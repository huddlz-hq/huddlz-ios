import Foundation
import Observation

/// Loads a huddl's details as the current viewer and drops member-only details when the viewer changes.
@MainActor
@Observable
final class HuddlDetailStore {
    let id: Huddl.ID
    private(set) var huddl: Huddl?
    private(set) var errorMessage: String?
    private let client: DiscoveryClient
    private var revision = UUID()
    private var loadedToken: String?
    /// Showing what the list knew, until the first load.
    private var isListed: Bool

    /// Pass the huddl from the list it was opened from, and the page starts with that.
    init(id: Huddl.ID, listed: Huddl? = nil, client: DiscoveryClient? = nil) {
        self.id = id
        huddl = listed
        isListed = listed != nil
        self.client = client ?? DiscoveryClient()
    }

    func load(token: String? = nil) async {
        let request = UUID()
        revision = request
        if isListed {
            // The same person was just looking at the list.
            loadedToken = token
            isListed = false
        }
        // Drop member-only details as soon as a signed-in viewer leaves, but keep a public huddl on screen while a visitor signs in.
        if loadedToken != nil, loadedToken != token {
            huddl = nil
            loadedToken = nil
        }
        errorMessage = nil
        do {
            let result = try await client.detail(id: id, token: token)
            guard !Task.isCancelled, request == revision else { return }
            huddl = result
            loadedToken = token
        } catch {
            guard !Task.isCancelled, request == revision else { return }
            let accessRevoked: Bool
            switch error {
            case DiscoveryError.notFound, DiscoveryError.forbidden: accessRevoked = true
            default: accessRevoked = false
            }
            if huddl == nil || accessRevoked {
                huddl = nil
                loadedToken = nil
                errorMessage = error.localizedDescription
            }
        }
    }
}
