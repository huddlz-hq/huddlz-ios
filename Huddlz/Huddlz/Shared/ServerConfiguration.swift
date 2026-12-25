import Foundation

enum ServerConfiguration {
    nonisolated static let productionURL = URL(string: "https://huddlz.com")!

    #if DEBUG
    nonisolated static let usesTestFixtures = ProcessInfo.processInfo.environment["HUDDLZ_UI_HTTP_SCRIPT"] != nil
        || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    #endif

    nonisolated static let baseURL: URL = {
        #if SWIFT_PACKAGE
        // The standalone store tests run without an app bundle.
        return productionURL
        #else
        #if DEBUG
        // Fixture pagination links use the production origin even with a local override.
        if usesTestFixtures { return productionURL }
        #endif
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
