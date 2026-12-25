import Foundation

/// The page a push notification is about. The server names at most one.
nonisolated enum NotificationPage: Hashable, Sendable {
    case huddl(String)
    case group(String)
    /// For what the app cannot do yet, such as answering an invitation.
    case website(URL)

    init?(payload: [AnyHashable: Any], website: URL) {
        if let id = payload["huddl_id"] as? String, !id.isEmpty {
            self = .huddl(id)
        } else if let id = payload["group_id"] as? String, !id.isEmpty {
            self = .group(id)
        } else if let url = (payload["url"] as? String).flatMap(URL.init(string:)),
                  url.scheme == website.scheme, url.host() == website.host(), url.port == website.port,
                  url.user == nil, url.password == nil {
            // Only huddlz itself: a notification must not be able to open any other site.
            self = .website(url)
        } else {
            return nil
        }
    }
}
