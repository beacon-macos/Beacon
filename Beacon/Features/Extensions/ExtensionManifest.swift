import Foundation

nonisolated struct ExtensionIcon: Codable, Hashable, Sendable {
    var app: String?
    var file: String?
    var symbol: String?
}

nonisolated struct ExtensionManifest: Codable, Hashable, Sendable {
    struct Command: Codable, Hashable, Sendable {
        let id: String
        let title: String
        var subtitle: String?
        var placeholder: String?
        /// Whether the command runs again for the text typed so far, instead of Beacon filtering its items.
        var live: Bool?
    }

    /// Something the person enters on the extension's page in Beacon Settings.
    struct Setting: Codable, Hashable, Identifiable, Sendable {
        enum Kind: String, Codable, Sendable {
            /// An https address that the extension may send data to.
            case url
        }

        let id: String
        let title: String
        var description: String?
        let type: Kind
    }

    let id: String
    let name: String
    let description: String
    let version: String
    var author: String?
    var icon: ExtensionIcon?
    let main: String
    let commands: [Command]
    var settings: [Setting]?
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
        let settings = settings ?? []
        guard settings.count <= 10,
              settings.allSatisfy({ Self.isValidIdentifier($0.id) }),
              Set(settings.map(\.id)).count == settings.count else {
            throw ExtensionError.invalidManifest("The settings are not valid.")
        }
        guard settings.isEmpty != (permissions?.send ?? false) else {
            throw ExtensionError.invalidManifest("Settings and the permission to send data need each other.")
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
    var settings: [ExtensionManifest.Setting] { manifest.settings ?? [] }
    var scriptURL: URL { directory.appending(path: manifest.main) }
}
