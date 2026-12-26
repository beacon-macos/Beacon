import Foundation
import Testing
@testable import Beacon

struct ExtensionRuntimeTests {
    private let access = ExtensionAccess(permissions: .recentItems)

    @Test func runtimeReturnsItemsFromTheRegisteredCommand() throws {
        let items = try ExtensionRuntime.runCommand("open-recent", source: ExtensionScript.recentItems, access: access)

        #expect(items.map(\.title) == ["Alpha", "Beta"])
        #expect(items[0].subtitle == "~/alpha")
        #expect(items[0].action == .open(target: "~/alpha", application: "com.example.editor"))
        #expect(items[1].action == .open(target: "https://example.com/beta", application: nil))
    }

    @Test func runtimeReportsScriptErrorsAndMissingCommands() {
        #expect(throws: ExtensionError.commandNotFound("missing")) {
            try ExtensionRuntime.runCommand("missing", source: ExtensionScript.recentItems, access: access)
        }
        #expect(throws: ExtensionError.self) {
            try ExtensionRuntime.runCommand("broken", source: """
                beacon.registerCommand("broken", () => { throw new Error("boom"); });
                """, access: access)
        }
        #expect(throws: ExtensionError.self) {
            try ExtensionRuntime.runCommand("unsupported", source: """
                beacon.registerCommand("unsupported", () => [{ title: "Run", action: { type: "shell" } }]);
                """, access: access)
        }
        #expect((try? ExtensionRuntime.runCommand("empty", source: """
            beacon.registerCommand("empty", () => undefined);
            """, access: access)) == [])
    }

    @Test(arguments: ["open-recent", "missing", "broken"])
    func runtimeReleasesTheScriptAfterARun(commandID: String) {
        let script = ExtensionScript.recentItems + """
            beacon.registerCommand("broken", () => { throw new Error("boom"); });
            """
        weak var releasedWithScript: ReleaseProbe?
        autoreleasepool {
            let probe = ReleaseProbe()
            releasedWithScript = probe
            let sender = ExtensionSender { _, _ in
                withExtendedLifetime(probe) { ExtensionSender.Response(status: 200, text: "") }
            }
            _ = try? ExtensionRuntime.runCommand(commandID, source: script, access: access, sender: sender)
        }

        #expect(releasedWithScript == nil)
    }

    @Test func runtimeReadsFilesAndSQLiteDatabases() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let textURL = directory.appending(path: "notes.txt")
        try "Gamma".write(to: textURL, atomically: true, encoding: .utf8)
        let databaseURL = directory.appending(path: "state.db")
        try createSQLiteDatabase(at: databaseURL, running: """
            CREATE TABLE items (name TEXT, position INTEGER);
            INSERT INTO items VALUES ('Delta', 2), ('Epsilon', 1);
            """)

        let items = try ExtensionRuntime.runCommand("read", source: """
            beacon.registerCommand("read", () => {
              const rows = beacon.querySQLite("\(databaseURL.path)", "SELECT name FROM items ORDER BY position");
              const names = [beacon.readFile("\(textURL.path)"), ...rows.map((row) => row.name)];
              if (beacon.readFile("\(directory.path)/missing.txt") !== null) names.push("unexpected");
              if (!beacon.fileExists("\(textURL.path)")) names.push("unexpected");
              return names.map((name) => ({ title: name, action: { type: "open", target: "/" } }));
            });
            """, access: access(home: directory))

        #expect(items.map(\.title) == ["Gamma", "Epsilon", "Delta"])
    }

    @Test func sqliteErrorsCanBeCaughtByTheScript() throws {
        let items = try ExtensionRuntime.runCommand("query", source: """
            beacon.registerCommand("query", () => {
              try {
                beacon.querySQLite("/nonexistent/state.db", "SELECT 1");
                return [];
              } catch (error) {
                return [{ title: "caught", action: { type: "open", target: "/" } }];
              }
            });
            """, access: access)

        #expect(items.map(\.title) == ["caught"])
    }

    @Test func sqliteQueriesCannotWriteFiles() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appending(path: "state.db")
        try createSQLiteDatabase(at: databaseURL, running: "CREATE TABLE items (name TEXT)")
        let copyURL = directory.appending(path: "copy.db")

        let items = try ExtensionRuntime.runCommand("query", source: """
            beacon.registerCommand("query", () => {
              try {
                beacon.querySQLite("\(databaseURL.path)", "VACUUM INTO '\(copyURL.path)'");
                return [];
              } catch (error) {
                return [{ title: String(error.message), action: { type: "open", target: "/" } }];
              }
            });
            """, access: access(home: directory))

        #expect(items.map(\.title) == ["Only statements that read the database are allowed."])
        #expect(!FileManager.default.fileExists(atPath: copyURL.path))
    }

    @Test func actionTargetsResolveToPathsAndURLs() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        #expect(ExtensionAction.url(forTarget: "/tmp/project") == URL(filePath: "/tmp/project"))
        #expect(ExtensionAction.url(forTarget: "~/project")?.path == home + "/project")
        #expect(ExtensionAction.url(forTarget: "vscode://file/tmp/project")?.scheme == "vscode")
        #expect(ExtensionAction.url(forTarget: "relative/project") == nil)
    }

    @Test func optionsMayOpenOnlyWhatThePermissionsList() {
        #expect(throws: ExtensionError.self) {
            try ExtensionRuntime.runCommand("open-recent", source: """
                beacon.registerCommand("open-recent", () => [{
                  title: "Alpha",
                  action: { type: "open", target: "https://example.com/alpha" },
                  options: [{ title: "Elsewhere", action: { type: "open", target: "https://example.org/alpha" } }],
                }]);
                """, access: access)
        }
    }

    @Test func scriptsPasteOnlyTheTextTheyShow() throws {
        func run(_ item: String) throws -> [ExtensionItem] {
            try ExtensionRuntime.runCommand(
                "run",
                source: "beacon.registerCommand('run', () => [\(item)]);",
                access: ExtensionAccess(permissions: ExtensionPermissions())
            )
        }
        #expect(try run("{ title: 'a', action: { type: 'paste', text: 'a' } }").map(\.action) == [.paste("a")])
        #expect(throws: ExtensionError.self) { try run("{ title: 'a', action: { type: 'paste', text: 'b' } }") }
        #expect(throws: ExtensionError.self) {
            try run("""
                { title: 'a', action: { type: 'copy', text: 'a' }, \
                options: [{ title: 'a', action: { type: 'paste', text: 'b' } }] }
                """)
        }
    }

    // MARK: - Helpers

    private func access(home: URL) -> ExtensionAccess {
        ExtensionAccess(permissions: ExtensionPermissions(read: ["~"]), homeDirectory: home)
    }
}

private final class ReleaseProbe: Sendable {}
