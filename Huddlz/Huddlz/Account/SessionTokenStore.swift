import Foundation
import Security

actor SessionTokenStore {
    private let service: String
    init(service: String) { self.service = service }

    nonisolated func forServer(_ baseURL: URL) -> SessionTokenStore {
        // Keep the original Keychain entry for people already signed in to production.
        guard baseURL != ServerConfiguration.productionURL else { return self }
        return SessionTokenStore(service: service + "." + baseURL.absoluteString)
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "session-token"]
    }

    func load() throws -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let token = String(data: data, encoding: .utf8) else { throw TokenStoreError.unavailable }
        return token
    }

    func save(_ token: String) throws {
        let values: [String: Any] = [kSecValueData as String: Data(token.utf8),
                                    kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw TokenStoreError.unavailable }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw TokenStoreError.unavailable }
    }
}

enum TokenStoreError: Error { case unavailable }
