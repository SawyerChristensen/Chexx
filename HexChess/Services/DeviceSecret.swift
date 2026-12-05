import Foundation
import Security

/// This device's way into its account (`docs/CLOUDFLARE_PLAN.md` §3.1): 32 random bytes, made the
/// first time they are asked for and kept in the keychain, which an update of the app keeps. The
/// server keeps only a hash. Every account signed in on this device holds it, so it alone signs the
/// app in again when a session runs out.
///
/// Kept on this device and in its backups, never in iCloud: a phone that is not this one is
/// another device, and finds its player through Game Center.
struct DeviceSecret {
    /// The secret, made now if there is none.
    let current: () throws -> String
    /// A new secret in place of the old: the device is a stranger to its account from now on.
    let renew: () throws -> String

    /// The keychain's.
    static let keychain = DeviceSecret(
        current: { try Keychain.read() ?? Keychain.make() },
        renew: {
            try Keychain.delete()
            return try Keychain.make()
        })

    /// Kept in memory only: for tests.
    static func inMemory(_ initial: String = DeviceSecret.random()) -> DeviceSecret {
        let box = SecretBox(value: initial)
        return DeviceSecret(current: { box.value }, renew: {
            box.value = random()
            return box.value
        })
    }

    /// 32 random bytes, base64url without padding: 43 characters, as the server expects.
    static func random() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// The in-memory secret, changed only by `renew`.
private final class SecretBox {
    var value: String

    init(value: String) { self.value = value }
}

enum KeychainError: Error {
    /// Still locked after a restart, say. Nothing is made then: a new secret would be a new guest.
    case status(OSStatus)
}

private enum Keychain {
    static let service = "SawyerChristensen.Chexx.device"
    static let account = "secret"

    private static var base: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    static func read() throws -> String? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError.status(status) }
        return String(data: data, encoding: .utf8)
    }

    static func make() throws -> String {
        let secret = DeviceSecret.random()
        var item = base
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        item[kSecValueData as String] = Data(secret.utf8)
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.status(status) }
        return secret
    }

    static func delete() throws {
        let status = SecItemDelete(base as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.status(status) }
    }
}
