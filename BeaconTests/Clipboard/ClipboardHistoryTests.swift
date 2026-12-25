import AppKit
import Foundation
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import Beacon

@MainActor
struct ClipboardHistoryTests {

    private nonisolated static let safari = ClipboardHistory.Source(name: "Safari", bundleIdentifier: "com.apple.Safari")

    @MainActor
    private struct Fixture {
        let history: ClipboardHistory
        let pasteboard: NSPasteboard
        let defaults: UserDefaults
        let keychain: InMemoryClipboardKeychain
        let directory: URL

        func copy(_ text: String, markedAs types: [NSPasteboard.PasteboardType] = []) {
            pasteboard.declareTypes([.string] + types, owner: nil)
            pasteboard.setString(text, forType: .string)
            for type in types {
                pasteboard.setData(Data(), forType: type)
            }
            history.checkPasteboard()
        }

        func copy(_ data: Data, as type: UTType, text: String? = nil) {
            pasteboard.clearContents()
            pasteboard.setData(data, forType: NSPasteboard.PasteboardType(type.identifier))
            if let text {
                pasteboard.setString(text, forType: .string)
            }
            history.checkPasteboard()
        }

        /// The files as another Beacon with the same key would read them.
        func savedEntries() async -> [ClipboardHistory.Entry]? {
            try? await ClipboardStore(directory: directory, keychain: keychain).load()
        }

        var savedFiles: [URL] {
            let store = directory.appending(path: "ClipboardHistory")
            return (try? FileManager.default.contentsOfDirectory(at: store, includingPropertiesForKeys: nil)) ?? []
        }

        var unencryptedURL: URL {
            directory.appending(path: "ClipboardHistory.json")
        }

        func restoredHistory() async -> ClipboardHistory {
            let history = ClipboardHistory(
                store: ClipboardStore(directory: directory, keychain: keychain),
                pasteboard: pasteboard,
                defaults: defaults
            )
            await history.load()
            return history
        }

        func cleanUp() {
            pasteboard.releaseGlobally()
            try? FileManager.default.removeItem(at: directory)
        }
    }

    @Test func copiedTextIsRecordedNewestFirstWithoutDuplicates() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }

        fixture.copy("one")
        fixture.copy("two")
        fixture.history.checkPasteboard()
        #expect(fixture.history.entries.map(\.text) == ["two", "one"])

        fixture.copy("one")
        #expect(fixture.history.entries.map(\.text) == ["one", "two"])
        #expect(fixture.history.entries.allSatisfy { $0.source == Self.safari })
    }

    @Test func privateBlankFileAndOversizedCopiesAreSkipped() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }

        fixture.copy("hunter2", markedAs: [NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")])
        fixture.copy("one-time code", markedAs: [NSPasteboard.PasteboardType("org.nspasteboard.TransientType")])
        fixture.copy(" \n\t ")
        fixture.copy("Report.pdf", markedAs: [.fileURL])
        fixture.copy(String(repeating: "a", count: ClipboardHistory.maximumTextLength + 1))
        #expect(fixture.history.entries.isEmpty)

        fixture.copy(String(repeating: "a", count: ClipboardHistory.maximumTextLength))
        #expect(fixture.history.entries.count == 1)
    }

    @Test func onlyTheNewestEntriesAreKept() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }

        for number in 1...(ClipboardHistory.maximumEntryCount + 5) {
            fixture.copy("item \(number)")
        }

        #expect(fixture.history.entries.count == ClipboardHistory.maximumEntryCount)
        #expect(fixture.history.entries.first?.text == "item \(ClipboardHistory.maximumEntryCount + 5)")
        #expect(fixture.history.entries.last?.text == "item 6")
    }

    @Test func historyIsSavedAndRestored() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }

        fixture.copy("one")
        fixture.copy("two")
        await waitUntilSaved(["two", "one"], by: fixture)

        let restored = await fixture.restoredHistory()
        #expect(restored.entries.map(\.id) == fixture.history.entries.map(\.id))
        #expect(restored.entries.map(\.text) == ["two", "one"])
        #expect(restored.entries.allSatisfy { $0.source == Self.safari })

        fixture.history.remove(try #require(fixture.history.entries.first))
        await waitUntilSaved(["one"], by: fixture)

        fixture.history.clear()
        try await waitUntil { fixture.savedFiles.isEmpty && fixture.keychain.state.withLock { $0.keys.isEmpty } }
    }

    @Test func turningHistoryOffDeletesItAndStopsRecording() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }

        fixture.copy("one")
        await waitUntilSaved(["one"], by: fixture)

        fixture.history.isEnabled = false
        #expect(fixture.history.entries.isEmpty)
        try await waitUntil { fixture.savedFiles.isEmpty && fixture.keychain.state.withLock { $0.keys.isEmpty } }

        fixture.copy("two")
        #expect(fixture.history.entries.isEmpty)
        let restored = await fixture.restoredHistory()
        #expect(!restored.isEnabled)
    }

    @Test func nothingIsRecordedBeforeTheSavedHistoryLoads() async throws {
        let fixture = try await makeFixture(named: #function, loads: false)
        defer { fixture.cleanUp() }
        try Self.unencryptedHistory(of: ["saved"]).write(to: fixture.unencryptedURL)

        fixture.copy("early")
        fixture.history.copy("from Beacon")
        #expect(fixture.history.entries.isEmpty)

        await fixture.history.load()
        fixture.copy("late")
        #expect(fixture.history.entries.map(\.text) == ["late", "saved"])
    }

    @Test func searchMatchesEveryWordAnywhereInTheText() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }

        fixture.copy("Hello Wörld from Beacon")
        fixture.copy("first line\nsecond line with café")

        #expect(fixture.history.entries(matching: "").count == 2)
        #expect(fixture.history.entries(matching: "  beacon WORLD ").map(\.text) == ["Hello Wörld from Beacon"])
        #expect(fixture.history.entries(matching: "cafe second").map(\.text) == ["first line\nsecond line with café"])
        #expect(fixture.history.entries(matching: "hello cafe").isEmpty)
    }

    @Test func previewShowsTheTextOnOneLine() {
        #expect(ClipboardHistory.preview(of: "\n\n  first line\n\tsecond   line ") == "first line second line")
        #expect(ClipboardHistory.preview(of: String(repeating: "a", count: 1_000)).count == 300)
    }

    @Test func launcherPagePastesTheSelectedEntryAfterDismissing() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history, workspace: workspace)
        var dismissalCount = 0
        model.onDismiss = {
            #expect(workspace.pasteCount == 0)
            dismissalCount += 1
        }
        fixture.copy("alpha")
        fixture.copy("beta")

        model.query = "clipboard history"
        try #require(model.results.first?.id == LauncherResultID.clipboardHistory)
        model.runSelected()
        #expect(model.isShowingClipboardHistory)
        #expect(model.query.isEmpty)
        #expect(model.results.map(\.title) == ["beta", "alpha"])
        #expect(model.results.allSatisfy { $0.subtitle.hasPrefix("Safari · ") })
        #expect(dismissalCount == 0)

        model.moveSelection(by: 1)
        model.runSelected()
        #expect(dismissalCount == 1)
        #expect(workspace.pasteCount == 1)
        #expect(fixture.pasteboard.string(forType: .string) == "alpha")
        #expect(fixture.history.entries.map(\.text) == ["alpha", "beta"])
        #expect(fixture.history.entries.first?.source == Self.safari)
    }

    @Test func launcherPageFiltersAndDeletesEntries() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history)
        fixture.copy("alpha")
        fixture.copy("beta")

        model.openClipboardHistory()
        #expect(!model.chooseOption(.toggleFavorite))
        model.query = "alp"
        #expect(model.results.map(\.title) == ["alpha"])

        #expect(model.removeSelectedClipboardEntry())
        #expect(model.results.isEmpty)
        #expect(fixture.history.entries.map(\.text) == ["beta"])
        #expect(!model.removeSelectedClipboardEntry())

        fixture.copy("gamma")
        model.query = ""
        #expect(model.results.map(\.title) == ["gamma", "beta"])

        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == ["Copy", "Delete"])
        model.moveSelection(by: 1)
        model.runSelected()
        #expect(model.optionsMenu == nil)
        #expect(model.results.map(\.title) == ["beta"])

        model.goBack()
        #expect(!model.isShowingPage)
        #expect(!model.removeSelectedClipboardEntry())
    }

    @Test func copiedCalculationIsRecordedFromBeacon() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let model = LauncherModel(
            defaults: fixture.defaults,
            clipboardHistory: fixture.history,
            locale: Locale(identifier: "en_US")
        )

        model.query = "2+2"
        try #require(model.results.first?.id == LauncherResultID.calculation)
        model.runSelected()

        #expect(fixture.pasteboard.string(forType: .string) == "4")
        #expect(fixture.history.entries.map(\.text) == ["4"])
        #expect(fixture.history.entries.first?.source?.name == "Beacon")
    }

    @Test func historyIsEncryptedWithAKeyFromTheKeychain() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let png = try Self.image(width: 40, height: 30, as: .png)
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
        let directory = fixture.directory.appending(path: "ClipboardHistory")
        let attributes = try FileManager.default.attributesOfItem(atPath: directory.path)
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
        let fixture = try await makeFixture(named: #function, loads: false)
        defer { fixture.cleanUp() }
        try Self.unencryptedHistory(of: ["two", "one"]).write(to: fixture.unencryptedURL)

        await fixture.history.load()
        #expect(fixture.history.entries.map(\.text) == ["two", "one"])
        #expect(!FileManager.default.fileExists(atPath: fixture.unencryptedURL.path))
        #expect(await fixture.savedEntries()?.map(\.text) == ["two", "one"])
    }

    @Test func lockedKeychainKeepsTheHistoryUntilItIsUnlocked() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        fixture.copy("one")
        await waitUntilSaved(["one"], by: fixture)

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

    @Test func copiedImageIsRecordedOnceAndCopiedBack() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let png = try Self.image(width: 400, height: 300, as: .png)
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        fixture.copy("text")
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.first?.image != nil }
        #expect(fixture.history.entries.count == 2)

        let entry = try #require(fixture.history.entries.first)
        #expect(entry.image?.title == "Image 400 × 300")
        #expect(NSImage(data: try #require(entry.image?.thumbnail)) != nil)
        await fixture.history.waitUntilSaved()
        #expect(fixture.savedFiles.count == 3)

        fixture.copy("later")
        let restored = await fixture.restoredHistory()
        #expect(await restored.copyImage(of: entry))
        #expect(fixture.pasteboard.data(forType: .png) == png)
        #expect(restored.entries.first?.id == entry.id)
    }

    @Test func uncompressedImagesAreSavedAsPNG() async throws {
        let tiff = try Self.image(width: 400, height: 300, as: .tiff)
        let prepared = try #require(await ClipboardImage.prepare(tiff, type: .tiff))
        #expect(prepared.image.type == UTType.png.identifier)
        #expect(prepared.data.count < tiff.count)
        #expect(prepared.image.byteCount == prepared.data.count)
        #expect(await ClipboardImage.prepare(Data("not an image".utf8), type: .png) == nil)
    }

    @Test func imageIsPreferredOnlyToTheAddressNextToIt() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let png = try Self.image(width: 4, height: 3, as: .png)
        fixture.copy(png, as: .png, text: "A1\tB1")
        #expect(fixture.history.entries.map(\.text) == ["A1\tB1"])
        fixture.copy(png, as: .png, text: "https://example.com/image.png")
        try await waitUntil { fixture.history.entries.first?.image != nil }
    }

    @Test func privateImagesAreSkipped() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        fixture.pasteboard.declareTypes([.png, concealed], owner: nil)
        fixture.pasteboard.setData(try Self.image(width: 4, height: 3, as: .png), forType: .png)
        fixture.history.checkPasteboard()
        await fixture.history.waitUntilSaved()
        #expect(fixture.history.entries.isEmpty)
        #expect(fixture.savedFiles.isEmpty)
    }

    @Test func imageCopiedJustBeforeClearingIsNotKept() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        fixture.copy(try Self.image(width: 1_000, height: 1_000, as: .tiff), as: .tiff)
        fixture.history.clear()
        await fixture.history.waitUntilSaved()
        #expect(fixture.history.entries.isEmpty)
        #expect(fixture.savedFiles.allSatisfy { $0.lastPathComponent == "Key" })
    }

    @Test func removedImageIsDeletedFromTheDisk() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        fixture.copy("text")
        fixture.copy(try Self.image(width: 4, height: 3, as: .png), as: .png)
        try await waitUntil { fixture.history.entries.count == 2 }
        let image = try #require(fixture.history.entries.first)

        fixture.history.remove(image)
        await fixture.history.waitUntilSaved()
        #expect(Set(fixture.savedFiles.map(\.lastPathComponent)) == ["Index", "Key"])
        #expect(await !fixture.history.copyImage(of: image))
    }

    @Test func launcherPagePastesTheSelectedImage() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history, workspace: workspace)
        let png = try Self.image(width: 4, height: 3, as: .png)
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        fixture.copy("text")

        model.openClipboardHistory()
        model.query = "image"
        #expect(model.results.map(\.title) == ["Image 4 × 3"])
        #expect(model.results.first?.thumbnail != nil)
        model.runSelected()
        #expect(model.imagePreview != nil)
        try await waitUntil { model.imagePreview?.image != nil }
        #expect(workspace.pasteCount == 0)
        #expect(fixture.pasteboard.string(forType: .string) == "text")
        model.runSelected()
        try await waitUntil { workspace.pasteCount == 1 }
        #expect(fixture.pasteboard.data(forType: .png) == png)

        #expect(model.chooseOption(.copyClipboardEntry(try #require(fixture.history.entries.first))))
        try await Task.sleep(for: .milliseconds(100))
        #expect(workspace.pasteCount == 1)
        #expect(model.chooseOption(.pasteClipboardEntry(try #require(fixture.history.entries.first))))
        try await waitUntil { workspace.pasteCount == 2 }
    }

    @Test func pressingReturnAgainPastesTheImageOnlyOnce() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history, workspace: workspace)
        fixture.copy(try Self.image(width: 4, height: 3, as: .png), as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        model.openClipboardHistory()

        for expectedCount in 1...2 {
            model.selectResult(at: 0)
            model.runSelected()
            model.runSelected()
            model.runSelected()
            try await waitUntil { workspace.pasteCount >= expectedCount }
            try await Task.sleep(for: .milliseconds(100))
            #expect(workspace.pasteCount == expectedCount)
        }
    }

    @Test func imagePreviewClosesWithoutLeavingThePage() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history)
        fixture.copy("text")
        fixture.copy(try Self.image(width: 4, height: 3, as: .png), as: .png)
        try await waitUntil { fixture.history.entries.count == 2 }
        model.openClipboardHistory()

        let ways: [(LauncherModel) -> Void] = [
            { $0.goBack() },
            { $0.moveSelection(by: 1) },
            { $0.query = "i" },
            { $0.closeImagePreview() }
        ]
        for close in ways {
            model.query = ""
            model.selectResult(at: 0)
            model.runSelected()
            #expect(model.imagePreview != nil)
            close(model)
            #expect(model.imagePreview == nil)
            #expect(model.isShowingClipboardHistory)
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.imagePreview == nil)
        #expect(model.errorMessage == nil)
    }

    @Test func imagePreviewStaysOnItsImageWhenTheHistoryChanges() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history, workspace: workspace)
        let png = try Self.image(width: 4, height: 3, as: .png)
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        model.openClipboardHistory()
        model.runSelected()

        fixture.copy("copied meanwhile")
        #expect(model.selectedResult?.title == "Image 4 × 3")
        model.runSelected()
        try await waitUntil { workspace.pasteCount == 1 }
        #expect(fixture.pasteboard.data(forType: .png) == png)

        model.selectResult(at: 0)
        model.runSelected()
        model.deleteSelected()
        #expect(model.imagePreview == nil)
        #expect(fixture.history.entries.map(\.text) == ["copied meanwhile"])
    }

    @Test func unreadableImageShowsAnErrorInsteadOfThePreview() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        let model = LauncherModel(defaults: fixture.defaults, clipboardHistory: fixture.history)
        fixture.copy(try Self.image(width: 4, height: 3, as: .png), as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        await fixture.history.waitUntilSaved()
        let id = try #require(fixture.history.entries.first?.id.uuidString)
        try FileManager.default.removeItem(at: #require(fixture.savedFiles.first { $0.lastPathComponent == id }))

        model.openClipboardHistory()
        model.runSelected()
        try await waitUntil { model.errorMessage != nil }
        #expect(model.imagePreview == nil)
    }

    @Test func historyIsFreedWhileItsTimerRunsAndImagesArePrepared() async throws {
        let fixture = try await makeFixture(named: #function)
        defer { fixture.cleanUp() }
        weak var history: ClipboardHistory?
        do {
            let temporary = ClipboardHistory(defaults: fixture.defaults, pasteboard: fixture.pasteboard)
            history = temporary
            await temporary.start()
            fixture.copy(try Self.image(width: 500, height: 500, as: .tiff), as: .tiff)
            temporary.checkPasteboard()
        }
        try await waitUntil { history == nil }
    }

    private static func image(width: Int, height: Int, as type: UTType) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        bitmap.setColor(.systemRed, atX: 0, y: 0)
        return try #require(bitmap.representation(using: type == .tiff ? .tiff : .png, properties: [:]))
    }

    private func makeFixture(named name: String, loads: Bool = true) async throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "BeaconClipboardHistoryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suiteName = "ClipboardHistoryTests.\(name)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let pasteboard = NSPasteboard.withUniqueName()
        let keychain = InMemoryClipboardKeychain()
        let history = ClipboardHistory(
            store: ClipboardStore(directory: directory, keychain: keychain),
            pasteboard: pasteboard,
            defaults: defaults,
            frontmostSource: { Self.safari }
        )
        if loads {
            await history.load()
        }
        return Fixture(
            history: history,
            pasteboard: pasteboard,
            defaults: defaults,
            keychain: keychain,
            directory: directory
        )
    }

    private func waitUntilSaved(_ texts: [String?], by fixture: Fixture) async {
        await fixture.history.waitUntilSaved()
        #expect(await fixture.savedEntries()?.map(\.text) == texts)
    }

    private static func unencryptedHistory(of texts: [String]) throws -> Data {
        struct SavedText: Encodable {
            let id = UUID()
            let text: String
            let date = Date.now
            let source = ClipboardHistoryTests.safari
        }
        return try JSONEncoder().encode(texts.map(SavedText.init))
    }
}
