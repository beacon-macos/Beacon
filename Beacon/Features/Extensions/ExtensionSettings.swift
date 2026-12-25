import Foundation
import Observation

/// Remembers what the person entered in the settings of each extension. An address can work like a password, so only
/// the person's own account can read the files.
@MainActor
@Observable
final class ExtensionSettings {
    private var addresses: [String: [String: URL]] = [:]
    private let directory: URL

    init(directory: URL) {
        self.directory = directory
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let saved = try? JSONDecoder().decode([String: String].self, from: data) else { continue }
            addresses[file.deletingPathExtension().lastPathComponent] = saved.compactMapValues(Self.address)
        }
    }

    func addresses(ofExtension extensionID: String) -> [String: URL] {
        addresses[extensionID] ?? [:]
    }

    /// Whether every setting of the extension has a value.
    func isComplete(for installedExtension: InstalledExtension) -> Bool {
        let saved = addresses(ofExtension: installedExtension.id)
        return installedExtension.settings.allSatisfy { saved[$0.id] != nil }
    }

    /// Saves the address, or removes the saved one when it is `nil`.
    func setAddress(_ address: URL?, of settingID: String, ofExtension extensionID: String) throws {
        var saved = addresses(ofExtension: extensionID)
        saved[settingID] = address

        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        let file = file(ofExtension: extensionID)
        try JSONEncoder().encode(saved.mapValues(\.absoluteString)).write(to: file, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        addresses[extensionID] = saved
    }

    func removeAll(ofExtension extensionID: String) {
        try? FileManager.default.removeItem(at: file(ofExtension: extensionID))
        addresses[extensionID] = nil
    }

    private func file(ofExtension extensionID: String) -> URL {
        directory.appending(path: "\(extensionID).json")
    }

    static func address(from text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              url.host()?.contains(".") == true,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
}
