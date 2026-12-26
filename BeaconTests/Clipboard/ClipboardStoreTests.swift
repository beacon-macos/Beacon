import Foundation
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import Beacon

@MainActor
struct ClipboardStoreTests {

    @Test func historyIsEncryptedWithAKeyFromTheKeychain() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let png = try ClipboardFixture.image(width: 40, height: 30, as: .png)
        fixture.copy("correct horse battery staple")
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 2 }
        await fixture.history.waitUntilSaved()

        #expect(fixture.savedFiles.count == 3)
        for file in fixture.savedFiles {
            let data = try Data(contentsOf: file)
            #expect(data.range(of: Data("horse".utf8)) == nil)
            #expect(data.range(of: png.prefix(8)) == nil)
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: fixture.storeDirectory.path)
        #expect(attributes[.posixPermissions] as? Int == 0o700)

        fixture.keychain.state.withLock { $0.keys = [:] }
        #expect(await fixture.savedEntries() == [])
        #expect(fixture.savedFiles.isEmpty)
    }

    @Test func changedOrSwappedFilesAreNotRead() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardStore(directory: directory, keychain: InMemoryClipboardKeychain())
        let ids = [UUID(), UUID()]
        try await store.saveImage(Data("one".utf8), id: ids[0])
        try await store.saveImage(Data("two".utf8), id: ids[1])
        #expect(await store.image(id: ids[0]) == Data("one".utf8))

        let files = ids.map { store.directory.appending(path: $0.uuidString) }
        try Data(contentsOf: files[1]).write(to: files[0])
        #expect(await store.image(id: ids[0]) == nil)

        var changed = try Data(contentsOf: files[1])
        changed[changed.count - 1] ^= 1
        try changed.write(to: files[1])
        #expect(await store.image(id: ids[1]) == nil)
    }

    @Test func unencryptedHistoryOfAnEarlierVersionIsEncryptedAndDeleted() async throws {
        let fixture = try await ClipboardFixture(loads: false)
        defer { fixture.cleanUp() }
        try fixture.writeUnencryptedHistory(of: ["two", "one"])

        await fixture.history.load()
        #expect(fixture.history.entries.map(\.text) == ["two", "one"])
        #expect(!FileManager.default.fileExists(atPath: fixture.unencryptedURL.path))
        #expect(await fixture.savedEntries()?.map(\.text) == ["two", "one"])
    }

    @Test func lockedKeychainKeepsTheHistoryUntilItIsUnlocked() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        fixture.copy("one")
        await fixture.expectSaved(["one"])

        fixture.keychain.state.withLock { $0.isLocked = true }
        let restored = await fixture.restoredHistory()
        #expect(restored.entries.isEmpty)
        fixture.copy("two")
        restored.checkPasteboard()
        #expect(restored.entries.isEmpty)

        fixture.keychain.state.withLock { $0.isLocked = false }
        await restored.load()
        #expect(restored.entries.last?.text == "one")
    }
}
