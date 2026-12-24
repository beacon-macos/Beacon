import Foundation

nonisolated struct ExtensionIcon: Codable, Hashable, Sendable {
    /// Bundle identifier of an application whose icon is shown.
    var app: String?
    /// Path of a file or folder whose Finder icon is shown.
    var file: String?
    /// Name of an SF Symbol.
    var symbol: String?
}

nonisolated struct ExtensionManifest: Codable, Hashable, Sendable {
    struct Command: Codable, Hashable, Sendable {
        let id: String
        let title: String
        var subtitle: String?
        var placeholder: String?
    }

    let id: String
    let name: String
    let description: String
    let version: String
    var author: String?
    var icon: ExtensionIcon?
    let main: String
    let commands: [Command]
    var permissions: ExtensionPermissions?

    func validate() throws {
        guard Self.isValidIdentifier(id) else {
            throw ExtensionError.invalidManifest("“\(id)” is not a valid extension identifier.")
        }
        guard !main.isEmpty,
              !main.hasPrefix("."),
              !main.contains("/"),
              main.hasSuffix(".js") else {
            throw ExtensionError.invalidManifest("“\(main)” is not a valid script file name.")
        }
        guard !commands.isEmpty else {
            throw ExtensionError.invalidManifest("The extension does not declare any commands.")
        }
        for command in commands where !Self.isValidIdentifier(command.id) {
            throw ExtensionError.invalidManifest("“\(command.id)” is not a valid command identifier.")
        }
        try permissions?.validate()
    }

    static func isValidIdentifier(_ value: String) -> Bool {
        guard let first = value.unicodeScalars.first, first != "-" else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || scalar == "-"
        }
    }
}

nonisolated struct ExtensionCatalog: Decodable, Sendable {
    struct Entry: Decodable, Hashable, Identifiable, Sendable {
        let id: String
        let name: String
        let description: String
        let version: String
        var icon: ExtensionIcon?
        var permissions: ExtensionPermissions?
        /// SHA-256 digests, in lowercase hexadecimal, of the files that were reviewed.
        var sha256: Digests?
    }

    struct Digests: Decodable, Hashable, Sendable {
        let manifest: String
        let main: String
    }

    let extensions: [Entry]
}

nonisolated struct InstalledExtension: Hashable, Identifiable, Sendable {
    let manifest: ExtensionManifest
    let directory: URL

    var id: String { manifest.id }
    var scriptURL: URL { directory.appending(path: manifest.main) }
}
