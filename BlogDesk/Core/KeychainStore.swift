import Foundation
import Security

struct StoredSession: Codable, Equatable {
    let siteURL: String
    let adminPath: String
    let cookie: String
    let csrf: String
    let username: String
    let totpEnabled: Bool
    let siteName: String?
    let version: String?
}

/// 会话 Cookie 与 CSRF Token 仅保存在 Keychain，不写入 UserDefaults。
enum KeychainStore {
    private static let service = "com.example.blogdesk.session"
    private static let account = "admin-session"

    static func save(_ session: StoredSession) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            _ = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        } else {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    static func load() -> StoredSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(StoredSession.self, from: data)
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}

enum ServerPreferences {
    private static let siteKey = "blogdesk.last.siteURL"
    private static let adminPathKey = "blogdesk.last.adminPath"

    static func load() -> (siteURL: String, adminPath: String) {
        let site = UserDefaults.standard.string(forKey: siteKey) ?? ""
        let adminPath = UserDefaults.standard.string(forKey: adminPathKey) ?? "admin"
        return (site, adminPath)
    }

    static func save(siteURL: String, adminPath: String) {
        UserDefaults.standard.set(siteURL, forKey: siteKey)
        UserDefaults.standard.set(adminPath, forKey: adminPathKey)
    }
}
