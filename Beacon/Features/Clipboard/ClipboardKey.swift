import CryptoKit
import Foundation
import Synchronization

/// The key that encrypts the clipboard history. The file holds only the name under which the keychain has it.
nonisolated final class ClipboardKey: Sendable {
    private struct Saved {
        let id: String
        let key: SymmetricKey
    }

    private let idURL: URL
    private let keychain: ClipboardKeychain
    private let saved = Mutex<Saved?>(nil)

    init(idURL: URL, keychain: ClipboardKeychain) {
        self.idURL = idURL
        self.keychain = keychain
    }

    func load() throws -> SymmetricKey? {
        try saved.withLock { saved in
            if let saved { return saved.key }
            guard let id = try? String(contentsOf: idURL, encoding: .utf8),
                  let data = try keychain.key(withID: id) else { return nil }
            let key = SymmetricKey(data: data)
            saved = Saved(id: id, key: key)
            return key
        }
    }

    func make() throws -> SymmetricKey {
        try saved.withLock { saved in
            let key = SymmetricKey(size: .bits256)
            saved = try add(key, sharedWith: nil)
            return key
        }
    }

    func remove() {
        saved.withLock { saved in
            if let id = saved?.id ?? (try? String(contentsOf: idURL, encoding: .utf8)) {
                keychain.remove(id: id)
            }
            saved = nil
        }
    }

    /// Lets an update of Beacon read the history. Has to run while this version is still installed, because the
    /// keychain compares the running application with its files.
    func share(withApplicationAt applicationURL: URL) throws {
        try saved.withLock { saved in
            guard let previous = saved else { return }
            saved = try add(previous.key, sharedWith: applicationURL)
            keychain.remove(id: previous.id)
        }
    }

    private func add(_ key: SymmetricKey, sharedWith applicationURL: URL?) throws -> Saved {
        let id = UUID().uuidString
        try keychain.add(key.withUnsafeBytes { Data($0) }, withID: id, sharedWith: applicationURL)
        do {
            try Data(id.utf8).write(to: idURL, options: .atomic)
        } catch {
            keychain.remove(id: id)
            throw error
        }
        return Saved(id: id, key: key)
    }
}
