import CryptoKit
import Foundation

/// Keeps the clipboard history encrypted, so that other programs, backups, and copies of the disk cannot read it.
actor ClipboardStore {
    typealias Entry = ClipboardHistory.Entry

    private enum FileName {
        static let index = "Index"
        static let key = "Key"
    }

    nonisolated static var defaultDirectory: URL {
#if DEBUG
        URL.applicationSupportDirectory.appending(path: "Beacon/Debug", directoryHint: .isDirectory)
#else
        URL.applicationSupportDirectory.appending(path: "Beacon", directoryHint: .isDirectory)
#endif
    }

    nonisolated let directory: URL
    /// Earlier versions saved the history here without encryption.
    nonisolated let unencryptedURL: URL
    private nonisolated let key: ClipboardKey
    private let indexURL: URL

    init(directory: URL, keychain: ClipboardKeychain) {
        self.directory = directory.appending(path: "ClipboardHistory", directoryHint: .isDirectory)
        unencryptedURL = directory.appending(path: "ClipboardHistory.json")
        indexURL = self.directory.appending(path: FileName.index)
        key = ClipboardKey(idURL: self.directory.appending(path: FileName.key), keychain: keychain)
    }

    nonisolated var hasSavedHistory: Bool {
        [directory, unencryptedURL].contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    nonisolated func handOver(to update: Updater.VerifiedUpdate) {
        try? key.handOver { try ClipboardKeyHandover.send($0, to: update) }
    }

    /// Throws when the keychain is locked. The history stays as it is then.
    func load() throws -> [Entry] {
        guard hasSavedHistory else { return [] }
        let encrypted = try encryptedEntries()
        if encrypted == nil {
            clearEncrypted()
        }
        let unencrypted = unencryptedEntries()
        let entries = Array((unencrypted + (encrypted ?? [])).prefix(ClipboardHistory.maximumEntryCount))
        if !unencrypted.isEmpty {
            try save(entries)
        }
        try? FileManager.default.removeItem(at: unencryptedURL)
        removeFiles(notIn: entries)
        return entries
    }

    func save(_ entries: [Entry]) throws {
        guard !entries.isEmpty else {
            clear()
            return
        }
        try write(JSONEncoder().encode(entries), to: indexURL)
    }

    func saveImage(_ data: Data, id: UUID) throws {
        try write(data, to: imageURL(id))
    }

    func image(id: UUID) -> Data? {
        read(imageURL(id))
    }

    func removeImages(ids: [UUID]) {
        for id in ids {
            try? FileManager.default.removeItem(at: imageURL(id))
        }
    }

    func clear() {
        clearEncrypted()
        try? FileManager.default.removeItem(at: unencryptedURL)
    }

    private func clearEncrypted() {
        key.remove()
        try? FileManager.default.removeItem(at: directory)
    }

    private func encryptedEntries() throws -> [Entry]? {
        guard try key.load() != nil, let data = read(indexURL),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return nil }
        return entries.filter {
            $0.image == nil || FileManager.default.fileExists(atPath: imageURL($0.id).path)
        }
    }

    private func unencryptedEntries() -> [Entry] {
        struct SavedText: Decodable {
            let id: UUID
            let text: String
            let date: Date
            let source: ClipboardHistory.Source?
        }
        guard let data = try? Data(contentsOf: unencryptedURL),
              let texts = try? JSONDecoder().decode([SavedText].self, from: data) else { return [] }
        return texts.map { Entry(id: $0.id, content: .text($0.text), date: $0.date, source: $0.source) }
    }

    private func removeFiles(notIn entries: [Entry]) {
        let names = Set(entries.map(\.id.uuidString) + [FileName.index, FileName.key])
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where !names.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func imageURL(_ id: UUID) -> URL {
        directory.appending(path: id.uuidString)
    }

    /// The name of the file is authenticated too, so one file cannot take the place of another.
    private func write(_ data: Data, to url: URL) throws {
        try makeDirectory()
        let key = try key.load() ?? key.make()
        let box = try AES.GCM.seal(data, using: key, authenticating: Data(url.lastPathComponent.utf8))
        try box.combined?.write(to: url, options: .atomic)
    }

    private func read(_ url: URL) -> Data? {
        guard let key = try? key.load(), let data = try? Data(contentsOf: url),
              let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        return try? AES.GCM.open(box, using: key, authenticating: Data(url.lastPathComponent.utf8))
    }

    private func makeDirectory() throws {
        guard !FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        var directory = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
    }
}
