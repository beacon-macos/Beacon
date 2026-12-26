import Foundation
import SQLite3
@testable import Beacon

enum ExtensionScript {
    static let recentItems = """
        beacon.registerCommand("open-recent", () => [
          { title: "Alpha", subtitle: "~/alpha", action: { type: "open", target: "~/alpha", application: "com.example.editor" } },
          { title: "Beta", action: { type: "open", target: "https://example.com/beta" } },
        ]);
        """
}

extension ExtensionPermissions {
    static let recentItems = ExtensionPermissions(applications: ["com.example.editor"], hosts: ["example.com"])
}

extension ExtensionManifest {
    static func recentItems(
        id: String = "test",
        version: String = "1.0.0",
        main: String = "main.js",
        commands: [Command] = [.init(id: "open-recent", title: "Open Recent", placeholder: "Search recent items")],
        permissions: ExtensionPermissions = .recentItems
    ) -> ExtensionManifest {
        ExtensionManifest(
            id: id,
            name: "Test Extension",
            description: "An extension used by the tests.",
            version: version,
            main: main,
            commands: commands,
            permissions: permissions
        )
    }

    static func live(
        commands: [Command] = [.init(id: "run", title: "Run Live", live: true)],
        settings: [Setting] = [],
        permissions: ExtensionPermissions? = nil
    ) -> ExtensionManifest {
        ExtensionManifest(
            id: "test",
            name: "Test Extension",
            description: "An extension used by the tests.",
            version: "1.0.0",
            main: "main.js",
            commands: commands,
            settings: settings,
            permissions: permissions ?? ExtensionPermissions(send: !settings.isEmpty)
        )
    }
}

extension ExtensionManifest.Setting {
    static let webhook = Self(id: "webhook", title: "Webhook", type: .url)
    static let token = Self(id: "token", title: "Token", type: .secret, header: "X-Token")
}

func createSQLiteDatabase(at url: URL, running sql: String) throws {
    var database: OpaquePointer?
    defer { sqlite3_close(database) }
    guard sqlite3_open(url.path, &database) == SQLITE_OK,
          sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
        throw CocoaError(.fileWriteUnknown)
    }
}
