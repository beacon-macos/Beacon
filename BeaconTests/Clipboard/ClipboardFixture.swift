import AppKit
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import Beacon

@MainActor
struct ClipboardFixture {
    nonisolated static let source = ClipboardHistory.Source(name: "Safari", bundleIdentifier: "com.apple.Safari")

    let history: ClipboardHistory
    let pasteboard = NSPasteboard.withUniqueName()
    let defaults: UserDefaults
    let keychain = InMemoryClipboardKeychain()
    let directory: URL

    init(named name: String = #function, file: String = #fileID, loads: Bool = true) async throws {
        directory = try temporaryDirectory()
        defaults = isolatedDefaults(named: name, file: file)
        history = ClipboardHistory(
            store: ClipboardStore(directory: directory, keychain: keychain),
            pasteboard: pasteboard,
            defaults: defaults,
            frontmostSource: { Self.source }
        )
        if loads {
            await history.load()
        }
    }

    func cleanUp() {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: directory)
    }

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

    func makeLauncher(workspace: Workspace = WorkspaceSpy()) -> LauncherModel {
        LauncherModel(defaults: defaults, clipboardHistory: history, workspace: workspace)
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

    static func image(width: Int = 4, height: Int = 3, as type: UTType = .png) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        bitmap.setColor(.systemRed, atX: 0, y: 0)
        return try #require(bitmap.representation(using: type == .tiff ? .tiff : .png, properties: [:]))
    }
}

extension ClipboardFixture {
    var storeDirectory: URL {
        directory.appending(path: "ClipboardHistory")
    }

    var unencryptedURL: URL {
        directory.appending(path: "ClipboardHistory.json")
    }

    var savedFiles: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: storeDirectory, includingPropertiesForKeys: nil)) ?? []
    }

    var hasNoKeys: Bool {
        keychain.state.withLock { $0.keys.isEmpty }
    }

    /// The files as another Beacon with the same key would read them.
    func savedEntries() async -> [ClipboardHistory.Entry]? {
        try? await ClipboardStore(directory: directory, keychain: keychain).load()
    }

    func expectSaved(_ texts: [String?], sourceLocation: SourceLocation = #_sourceLocation) async {
        await history.waitUntilSaved()
        #expect(await savedEntries()?.map(\.text) == texts, sourceLocation: sourceLocation)
    }

    func writeUnencryptedHistory(of texts: [String]) throws {
        struct SavedText: Encodable {
            let id = UUID()
            let text: String
            let date = Date.now
            let source = ClipboardFixture.source
        }
        try JSONEncoder().encode(texts.map(SavedText.init)).write(to: unencryptedURL)
    }
}

extension NSPasteboard.PasteboardType {
    static let concealed = Self("org.nspasteboard.ConcealedType")
    static let transient = Self("org.nspasteboard.TransientType")
}
