import CryptoKit
import Foundation
import Security

/// Encrypts history at rest with AES-GCM. The key lives in the Keychain on this device only.
public struct Vault: Sendable {
    private let key: SymmetricKey

    public init(key: SymmetricKey) {
        self.key = key
    }

    public func seal(_ plain: Data) throws -> Data {
        let box = try AES.GCM.seal(plain, using: key)
        guard let combined = box.combined else { throw VaultError.sealFailed }
        return combined
    }

    public func open(_ sealed: Data) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
    }
}

public enum VaultError: Error {
    case sealFailed
    case keychain(OSStatus)
    case badKey
}

public enum KeychainKey {
    /// Account of the history key. Older builds stored it under `legacyAccount`. Their Keychain entry was
    /// created before the signing certificate existed, so macOS asked for access again after every rebuild.
    /// The key is moved to a new entry that this build owns. The key bytes do not change, so the history
    /// stays readable.
    public static let currentAccount = "history-key-v2"
    public static let legacyAccount = "history-key"

    /// Returns the history key. Creates it the first time, and moves a legacy entry to `currentAccount`.
    public static func loadOrCreate(service: String, account: String = currentAccount,
                                    legacyAccount: String = legacyAccount) throws -> SymmetricKey {
        if let key = try read(service: service, account: account) {
            return key
        }
        if let legacy = try read(service: service, account: legacyAccount) {
            try save(legacy, service: service, account: account)
            guard try read(service: service, account: account) == legacy else { throw VaultError.badKey }
            // The new entry is verified, so the old copy can go.
            _ = SecItemDelete(query(service: service, account: legacyAccount) as CFDictionary)
            return legacy
        }
        let key = SymmetricKey(size: .bits256)
        try save(key, service: service, account: account)
        return key
    }

    private static func query(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func read(service: String, account: String) throws -> SymmetricKey? {
        var query = query(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw VaultError.keychain(status) }
        guard let data = item as? Data, data.count == 32 else { throw VaultError.badKey }
        return SymmetricKey(data: data)
    }

    private static func save(_ key: SymmetricKey, service: String, account: String) throws {
        var add = query(service: service, account: account)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw VaultError.keychain(status) }
    }
}

public enum ClipHasher {
    public static func hash(kind: ClipKind, payload: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: Data(kind.rawValue.utf8))
        hasher.update(data: payload)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
