import Foundation
import Security

/// Secrets (the GitHub token and the AI keys) stay in the iOS keychain on this phone only.
enum Keychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.mustafa163m.formulaagent",
         kSecAttrAccount as String: account]
    }

    static func read(_ account: String = "github-token") -> String {
        var search = query(account)
        search[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    @discardableResult
    static func save(_ value: String, account: String = "github-token") -> Bool {
        SecItemDelete(query(account) as CFDictionary)
        if value.isEmpty { return true }
        var add = query(account)
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
