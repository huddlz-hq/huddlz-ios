import Foundation

enum ServerConfiguration {
    static let productionURL = URL(string: "https://huddlz.com")!

    static let baseURL: URL = {
        #if SWIFT_PACKAGE
        // The standalone store tests run without an app bundle.
        return productionURL
        #else
        guard let value = Bundle.main.object(forInfoDictionaryKey: "HuddlzAPIBaseURL") as? String,
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
            preconditionFailure("HuddlzAPIBaseURL must be a valid HTTP or HTTPS base URL in Info.plist.")
        }
        return url
        #endif
    }()
}
