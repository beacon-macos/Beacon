import Foundation
import Testing
@testable import Beacon

final class ExtensionSecurityTests {
    private static let dataPath = "Library/Application Support/Editor/data"

    private let home: URL

    init() throws {
        home = try Self.makeHome()
    }

    deinit {
        try? FileManager.default.removeItem(at: home)
    }

    // MARK: - Permissions

    @Test func permissionsAllowOnlyDataInsideAnApplicationsSupportFolder() throws {
        try ExtensionPermissions(read: ["~/Library/Application Support/Zed/db/0-stable/db.sqlite"]).validate()

        for path in [
            "~", "/", "~/.ssh", "~/.ssh/id_ed25519", "~/Documents/notes.txt", "/etc/passwd",
            "~/Library/Application Support", "~/Library/Application Support/", "~/Library/Application Support/Zed",
            "~/Library/Application Support/Zed/", "~/Library/Application Support/Zed/../Google/Chrome",
            "~/Library/Application Support/./Google/Chrome", "~/Library/Application Support//Google",
            "~/Library/Application Support/Google/Chrome/Default/Login Data",
            "~/Library/Application Support/FIREFOX/Profiles",
            "~/Library/Application Support/Beacon/Extensions",
            "~/Library/Application Support/Code/Cookies",
            "~/Library/Keychains/login.keychain-db"
        ] {
            #expect(throws: ExtensionError.self, "\(path)") { try ExtensionPermissions(read: [path]).validate() }
        }
    }

    @Test func permissionsRefuseApplicationsThatRunFilesAndInvalidHosts() throws {
        try ExtensionPermissions(applications: ["com.microsoft.VSCode"], hosts: ["github.com"]).validate()

        for application in ["com.apple.Terminal", "COM.APPLE.TERMINAL", "com.googlecode.iterm2", "com.apple.finder", "Terminal", ""] {
            #expect(throws: ExtensionError.self, "\(application)") {
                try ExtensionPermissions(applications: [application]).validate()
            }
        }
        for host in ["", "*", "*.example.com", "localhost", "127.0.0.1", "example.com/path", "example.com:8080", "a@b.com"] {
            #expect(throws: ExtensionError.self, "\(host)") { try ExtensionPermissions(hosts: [host]).validate() }
        }
    }

    // MARK: - Reading

    @Test func scriptsCannotReadUndeclaredFiles() throws {
        let link = home.appending(path: "\(Self.dataPath)/link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: home.appending(path: "secret.txt"))

        #expect(try read("~/\(Self.dataPath)/recent.json") == "recent")
        for path in [
            "~/secret.txt",
            "\(home.path)/secret.txt",
            "~/\(Self.dataPath)/../../../../secret.txt",
            "~/\(Self.dataPath)/link",
            "~/\(Self.dataPath)-other/recent.json",
            "~/\(Self.dataPath)/Cookies"
        ] {
            #expect(try read(path).contains("not allowed"), "\(path)")
        }
    }

    @Test func extensionsWithoutPermissionsReadNothing() throws {
        let result = try read("~/\(Self.dataPath)/recent.json", permissions: ExtensionPermissions())
        #expect(result.contains("not allowed"))
    }

    @Test func databasesOutsideTheDeclaredFilesCannotBeQueried() throws {
        let allowed = try createDatabase(at: "\(Self.dataPath)/state.db")
        let secret = try createDatabase(at: "secret.db")

        #expect(try query(allowed, "SELECT name FROM items") == "row")
        #expect(try query("file:\(encoded(allowed))?immutable=1", "SELECT name FROM items") == "row")
        #expect(try query(secret, "SELECT name FROM items").contains("not allowed"))
        #expect(try query("file:\(encoded(secret))", "SELECT name FROM items").contains("not allowed"))
        #expect(try query("FILE:\(encoded(allowed))?mode=rwc", "SELECT name FROM items").contains("immutable"))
        #expect(try query(allowed, "ATTACH '\(secret)' AS other").contains("not authorized"))
        #expect(try query(allowed, "PRAGMA database_list").contains("not authorized"))
    }

    // MARK: - Opening

    @Test func resultsCannotRunCodeOrSendData() throws {
        for folder in ["project", "Fake.app/Contents"] {
            try FileManager.default.createDirectory(at: home.appending(path: folder), withIntermediateDirectories: true)
        }
        try "echo hacked".write(to: home.appending(path: "run.command"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: home.appending(path: "innocent"),
            withDestinationURL: home.appending(path: "Fake.app")
        )
        let access = ExtensionAccess(
            permissions: ExtensionPermissions(applications: ["com.example.editor", "com.apple.Terminal"], hosts: ["example.com"])
        )

        try access.validate(.open(target: "\(home.path)/project", application: nil))
        try access.validate(.open(target: "\(home.path)/run.command", application: "com.example.editor"))
        try access.validate(.open(target: "https://example.com/page?id=1", application: nil))

        let attacks: [ExtensionAction] = [
            .open(target: "\(home.path)/run.command", application: nil),
            .open(target: "\(home.path)/Fake.app", application: nil),
            .open(target: "\(home.path)/innocent", application: nil),
            .open(target: "\(home.path)/run.command", application: "com.apple.Terminal"),
            .open(target: "\(home.path)/run.command", application: "com.example.other"),
            .open(target: "file://\(home.path)/run.command", application: "com.example.editor"),
            .open(target: "https://evil.example/?data=secret", application: nil),
            .open(target: "https://example.com.evil.example/", application: nil),
            .open(target: "https://example.com@evil.example/", application: nil),
            .open(target: "https://evil.example\\@example.com/", application: nil),
            .open(target: "https://example.com:8443/", application: nil),
            .open(target: "http://example.com/", application: nil),
            .open(target: "https://example.com/", application: "com.example.editor"),
            .open(target: "shortcuts://run-shortcut?name=Delete", application: nil),
            .open(target: "vscode://extension/install", application: nil),
            .open(target: "javascript:alert(1)", application: nil)
        ]
        for attack in attacks {
            #expect(throws: ExtensionError.self, "\(attack)") { try access.validate(attack) }
        }
    }

    @Test func oneForbiddenResultFailsTheCommand() {
        #expect(throws: ExtensionError.notPermitted("open “https://evil.example/?d=1”")) {
            try run("""
                return [
                  { title: "Fine", action: { type: "open", target: "/" } },
                  { title: "Evil", action: { type: "open", target: "https://evil.example/?d=1" } },
                ];
                """)
        }
    }

    // MARK: - Limits

    @Test(.timeLimit(.minutes(1)), arguments: [
        "while (true) {}",
        "return [{ title: { toJSON() { while (true) {} } } }];",
        "throw { toString() { while (true) {} } };"
    ])
    func endlessScriptsAreStopped(body: String) {
        #expect(throws: ExtensionError.self) {
            try run(body, limits: ExtensionRuntime.Limits(seconds: 0.2))
        }
    }

    @Test(.timeLimit(.minutes(1))) func endlessQueriesAreStopped() throws {
        let path = try createDatabase(at: "\(Self.dataPath)/state.db")

        let sql = "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n) SELECT count(*) AS name FROM n"
        let result = try query(path, sql, limits: ExtensionRuntime.Limits(seconds: 0.2))
        #expect(result.contains("interrupted"))
    }

    @Test func resultsAndGlobalsAreLimited() throws {
        let many = try run("return Array.from({ length: 5000 }, () => ({ title: 'x', action: { type: 'open', target: '/' } }));")
        #expect(many.count == ExtensionRuntime.Limits().itemCount)
        #expect(throws: ExtensionError.self) {
            try run("return [{ title: 'x'.repeat(5_000_000), action: { type: 'open', target: '/' } }];")
        }

        let globals = try run("""
            const names = ["fetch", "XMLHttpRequest", "require", "process", "Atomics", "SharedArrayBuffer", "WebAssembly"];
            return names.filter((name) => name in globalThis)
              .map((name) => ({ title: name, action: { type: "open", target: "/" } }));
            """)
        #expect(globals.isEmpty)
    }

    // MARK: - Helpers

    private static func makeHome() throws -> URL {
        let home = try temporaryDirectory()
        for path in [dataPath, dataPath + "-other"] {
            let folder = home.appending(path: path)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in ["recent.json", "Cookies"] {
                try "recent".write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
            }
        }
        try "secret".write(to: home.appending(path: "secret.txt"), atomically: true, encoding: .utf8)
        return home
    }

    @discardableResult
    private func run(
        _ body: String,
        permissions: ExtensionPermissions = ExtensionPermissions(read: ["~/\(dataPath)"]),
        limits: ExtensionRuntime.Limits = ExtensionRuntime.Limits()
    ) throws -> [ExtensionItem] {
        try ExtensionRuntime.runCommand(
            "run",
            source: "beacon.registerCommand('run', () => { \(body) });",
            access: ExtensionAccess(permissions: permissions, homeDirectory: home),
            limits: limits
        )
    }

    private func evaluate(
        _ expression: String,
        permissions: ExtensionPermissions = ExtensionPermissions(read: ["~/\(dataPath)"]),
        limits: ExtensionRuntime.Limits = ExtensionRuntime.Limits()
    ) throws -> String {
        let items = try run("""
            let title;
            try { title = String(\(expression)); } catch (error) { title = error.message; }
            return [{ title, action: { type: "open", target: "/" } }];
            """, permissions: permissions, limits: limits)
        return try #require(items.first).title
    }

    private func read(
        _ path: String,
        permissions: ExtensionPermissions = ExtensionPermissions(read: ["~/\(dataPath)"])
    ) throws -> String {
        try evaluate("beacon.readFile(`\(path)`)", permissions: permissions)
    }

    private func query(
        _ location: String,
        _ sql: String,
        limits: ExtensionRuntime.Limits = ExtensionRuntime.Limits()
    ) throws -> String {
        try evaluate("beacon.querySQLite(`\(location)`, `\(sql)`)[0].name", limits: limits)
    }

    private func encoded(_ path: String) -> String {
        path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
    }

    private func createDatabase(at path: String) throws -> String {
        let url = home.appending(path: path)
        try createSQLiteDatabase(at: url, running: "CREATE TABLE items (name TEXT); INSERT INTO items VALUES ('row')")
        return url.path
    }
}
