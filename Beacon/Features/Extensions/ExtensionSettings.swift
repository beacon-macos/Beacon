import Foundation
import Observation

/// What makes a live command run for the typed text.
enum LiveCommandTrigger: String, CaseIterable, Identifiable {
    case pause
    case returnKey

    var id: Self { self }

    var displayName: String {
        switch self {
        case .pause: "After a pause"
        case .returnKey: "On Return"
        }
    }
}

/// Remembers what the person entered in the settings of each extension. The addresses and secrets work like
/// passwords, so only the person's own account can read the files.
@MainActor
@Observable
final class ExtensionSettings {
    /// Has a space, so no setting of an extension can have the same identifier.
    static let triggerID = "live trigger"

    private var values: [String: [String: String]] = [:]
    private let directory: URL

    init(directory: URL) {
        self.directory = directory
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let saved = try? JSONDecoder().decode([String: String].self, from: data) else { continue }
            values[file.deletingPathExtension().lastPathComponent] = saved
        }
    }

    /// The saved values by setting. Leaves out values that do not fit, because an update can change a setting's type.
    func values(for installedExtension: InstalledExtension) -> [String: String] {
        let saved = values[installedExtension.id] ?? [:]
        return installedExtension.settings.reduce(into: [:]) { values, setting in
            values[setting.id] = saved[setting.id].flatMap { Self.value(from: $0, for: setting.type) }
        }
    }

    /// Whether every setting of the extension has a value.
    func isComplete(for installedExtension: InstalledExtension) -> Bool {
        values(for: installedExtension).count == installedExtension.settings.count
    }

    func trigger(ofExtension extensionID: String) -> LiveCommandTrigger {
        values[extensionID]?[Self.triggerID].flatMap(LiveCommandTrigger.init) ?? .pause
    }

    /// Saves the value, or removes the saved one when it is `nil`.
    func setValue(_ value: String?, of settingID: String, ofExtension extensionID: String) throws {
        var saved = values[extensionID] ?? [:]
        saved[settingID] = value

        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        let file = file(ofExtension: extensionID)
        try JSONEncoder().encode(saved).write(to: file, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        values[extensionID] = saved
    }

    func removeAll(ofExtension extensionID: String) {
        try? FileManager.default.removeItem(at: file(ofExtension: extensionID))
        values[extensionID] = nil
    }

    private func file(ofExtension extensionID: String) -> URL {
        directory.appending(path: "\(extensionID).json")
    }

    /// The typed text without spaces around it, or `nil` if the setting cannot have it.
    static func value(from text: String, for type: ExtensionManifest.Setting.Kind) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch type {
        case .url:
            guard let url = URL(string: text),
                  url.scheme?.lowercased() == "https",
                  url.host()?.contains(".") == true,
                  url.user == nil, url.password == nil else { return nil }
            return url.absoluteString
        case .secret:
            // Anything else, such as a line break, could add another header.
            let isPrintable = text.utf8.allSatisfy { (0x20...0x7e).contains($0) }
            return (1...512).contains(text.count) && isPrintable ? text : nil
        }
    }
}
