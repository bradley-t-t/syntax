import Foundation
import Security

/// Keeps the API keys in the user's login keychain, one for each service.
enum AssistantKeychainService {
    private static func query(_ id: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.taylorurl.Syntax.assistant", kSecAttrAccount: id]
    }

    static func key(for id: String) -> String? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query(id).merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// An empty key removes the one stored.
    static func store(_ key: String, for id: String) throws {
        let deleted = SecItemDelete(query(id) as CFDictionary)
        guard deleted == errSecSuccess || deleted == errSecItemNotFound else { throw failure(deleted) }
        guard !key.isEmpty else { return }
        let item = query(id).merging([kSecValueData: Data(key.utf8), kSecAttrLabel: "Syntax AI key (\(id))"]) { $1 }
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else { throw failure(added) }
    }

    private static func failure(_ status: OSStatus) -> AssistantError {
        .refused(SecCopyErrorMessageString(status, nil) as String? ?? "The keychain could not be used.")
    }
}
