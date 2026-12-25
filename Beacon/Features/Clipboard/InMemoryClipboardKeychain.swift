#if DEBUG
import Foundation
import Synchronization

/// For tests, which must not change the keychain of the person who runs them.
nonisolated final class InMemoryClipboardKeychain: ClipboardKeychain {
    struct Locked: Error {}

    struct State {
        var keys: [String: Data] = [:]
        var isLocked = false
    }

    let state = Mutex(State())

    func key(withID id: String) throws -> Data? {
        try state.withLock { state in
            if state.isLocked { throw Locked() }
            return state.keys[id]
        }
    }

    func add(_ key: Data, withID id: String) throws {
        try state.withLock { state in
            if state.isLocked { throw Locked() }
            state.keys[id] = key
        }
    }

    func remove(id: String) {
        state.withLock { $0.keys[id] = nil }
    }
}
#endif
