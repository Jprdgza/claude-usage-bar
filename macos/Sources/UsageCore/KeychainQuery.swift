import Foundation
import Security

/// Builds the Keychain queries the app uses, so the attributes can be unit-tested (F8).
///
/// On macOS, `kSecAttrAccessible…ThisDeviceOnly` only takes effect in the data protection keychain
/// (`kSecUseDataProtectionKeychain`); in the legacy file keychain it's ignored. The data protection
/// keychain needs an app signed with a Team ID (and an application identifier), so the app uses it
/// only when that's available and otherwise stays on the file keychain.
public struct KeychainQuery: Sendable {
    public var service: String
    public var dataProtection: Bool

    public init(service: String, dataProtection: Bool) {
        self.service = service; self.dataProtection = dataProtection
    }

    public func base(_ account: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        if dataProtection { q[kSecUseDataProtectionKeychain as String] = true }
        return q
    }

    public func get(_ account: String) -> [String: Any] {
        var q = base(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        return q
    }

    public func add(_ account: String, value: Data) -> [String: Any] {
        var q = base(account)
        q[kSecValueData as String] = value
        // Only meaningful (and only honored) in the data protection keychain.
        if dataProtection { q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly }
        return q
    }

    public func delete(_ account: String) -> [String: Any] { base(account) }
}
