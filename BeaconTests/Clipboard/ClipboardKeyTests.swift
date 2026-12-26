import Foundation
import Synchronization
import Testing
@testable import Beacon

@MainActor
struct ClipboardKeyTests {

    @Test func keyIsReplacedOnlyWhenTheUpdateAddedIt() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let keychain = InMemoryClipboardKeychain()
        let idURL = directory.appending(path: "Key")
        let key = ClipboardKey(idURL: idURL, keychain: keychain)
        try key.handOver { _ in
            Issue.record("There is no key yet")
            return ""
        }

        let saved = try key.make()
        #expect(throws: CancellationError.self) { try key.handOver { _ in throw CancellationError() } }
        #expect(try ClipboardKey(idURL: idURL, keychain: keychain).load() == saved)

        try key.handOver { data in
            try keychain.add(data, withID: "update")
            return "update"
        }
        #expect(keychain.state.withLock { Array($0.keys.keys) } == ["update"])
        #expect(try ClipboardKey(idURL: idURL, keychain: keychain).load() == saved)
    }

    @Test func keyIsNotSentToAnApplicationOtherThanTheVerifiedOne() throws {
        let update = Updater.VerifiedUpdate(applicationURL: Bundle.main.bundleURL, codeHash: Data(count: 20))
        #expect(throws: ClipboardKeyHandover.Failure.unexpectedApplication) {
            try ClipboardKeyHandover.send(Data(count: 32), to: update)
        }
    }
}
