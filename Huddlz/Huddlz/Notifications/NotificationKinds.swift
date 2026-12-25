import Foundation

/// The kinds of notification the server sends. It names them, so a new kind needs no app update.
struct NotificationKinds: Decodable, Equatable {
    struct Switch: Decodable, Equatable, Identifiable {
        let key: String
        let label: String
        var enabled: Bool
        var id: String { key }
    }

    struct Kind: Decodable, Equatable, Identifiable {
        let key: String
        let label: String
        var id: String { key }
    }

    var switches: [Switch]
    /// Sent whenever notifications are on, such as a cancelled huddl.
    let alwaysSent: [Kind]
}
