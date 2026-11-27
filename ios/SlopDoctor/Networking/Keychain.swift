import Foundation
import Security

/// Keeps the bearer token in the Keychain, one item per server host, so a token for one
/// server is never sent to another. The admin key itself is never stored.
enum Keychain {
    private static let servicePrefix = "net.klevecz.slopdoctor.token."
    private static let account = "owner"

    static func service(for server: URL) -> String {
        let host = server.host()?.lowercased() ?? "unknown"
        if let port = server.port {
            return "\(servicePrefix)\(host):\(port)"
        }
        return servicePrefix + host
    }

    static func token(for server: URL) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service(for: server),
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func setToken(_ token: String, for server: URL) -> Bool {
        removeToken(for: server)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service(for: server),
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(token.utf8),
        ]
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func removeToken(for server: URL) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service(for: server),
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Forgets every server's token.
    static func removeAll() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword]
        SecItemDelete(query as CFDictionary)
    }
}
