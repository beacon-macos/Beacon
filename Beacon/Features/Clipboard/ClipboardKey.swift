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
            let id = UUID().uuidString
            try keychain.add(key.withUnsafeBytes { Data($0) }, withID: id)
            do {
                try Data(id.utf8).write(to: idURL, options: .atomic)
            } catch {
                keychain.remove(id: id)
                throw error
            }
            saved = Saved(id: id, key: key)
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

    /// Replaces the key in the keychain with the one that `add` adds there. `add` returns its name.
    func handOver(_ add: (Data) throws -> String) throws {
        try saved.withLock { saved in
            guard let previous = saved else { return }
            let id = try add(previous.key.withUnsafeBytes { Data($0) })
            try Data(id.utf8).write(to: idURL, options: .atomic)
            saved = Saved(id: id, key: previous.key)
            keychain.remove(id: previous.id)
        }
    }
}
