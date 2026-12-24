import Foundation
import Security

/// The API key lives only in the iPhone keychain.
enum Keychain {
    private static let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                              kSecAttrService as String: "neon.genapi",
                                              kSecAttrAccount as String: "key"]
    static func read() -> String {
        var q = base
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
    @discardableResult
    static func save(_ value: String) -> Bool {
        SecItemDelete(base as CFDictionary)
        if value.isEmpty { return true }
        var q = base
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}
