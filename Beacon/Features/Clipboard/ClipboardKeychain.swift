import Foundation
import Security

nonisolated protocol ClipboardKeychain: Sendable {
    /// Returns `nil` when there is no such key, or when it belongs to a Beacon with another signature.
    func key(withID id: String) throws -> Data?
    func add(_ key: Data, withID id: String, sharedWith applicationURL: URL?) throws
    func remove(id: String)
}

/// macOS gives a key only to the application that added it and to those it was shared with. Beacon has no developer
/// certificate, so every version counts as another application, and only the deprecated functions can share a key.
nonisolated struct SystemClipboardKeychain: ClipboardKeychain {
    struct Failure: Error {
        let status: OSStatus
    }

    let service: String

    func key(withID id: String) throws -> Data? {
        try requireUnlockedKeychain()
        var query = query(forID: id)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return result as? Data
        case errSecItemNotFound, errSecAuthFailed: return nil
        default: throw Failure(status: status)
        }
    }

    func add(_ key: Data, withID id: String, sharedWith applicationURL: URL?) throws {
        try requireUnlockedKeychain()
        var item = query(forID: id)
        item[kSecValueData] = key
        item[kSecAttrLabel] = "Beacon Clipboard History"
        if let applicationURL {
            item[kSecAttrAccess] = try access(sharedWith: applicationURL)
        }
        try check(SecItemAdd(item as CFDictionary, nil))
    }

    func remove(id: String) {
        SecKeychainSetUserInteractionAllowed(false)
        SecItemDelete(query(forID: id) as CFDictionary)
    }

    private func query(forID id: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: id]
    }

    private func access(sharedWith applicationURL: URL) throws -> SecAccess {
        var beacon: SecTrustedApplication?
        var other: SecTrustedApplication?
        var access: SecAccess?
        try check(SecTrustedApplicationCreateFromPath(nil, &beacon))
        try check(SecTrustedApplicationCreateFromPath(applicationURL.path, &other))
        let applications = [beacon, other].compactMap(\.self) as CFArray
        try check(SecAccessCreate("Beacon Clipboard History" as CFString, applications, &access))
        guard let access else { throw Failure(status: errSecInternalError) }
        return access
    }

    /// A locked keychain fails with the same error as a key of another application, which would delete the history.
    private func requireUnlockedKeychain() throws {
        SecKeychainSetUserInteractionAllowed(false)
        var status: SecKeychainStatus = 0
        try check(SecKeychainGetStatus(nil, &status))
        guard status & kSecUnlockStateStatus != 0 else { throw Failure(status: errSecInteractionNotAllowed) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw Failure(status: status) }
    }
}
