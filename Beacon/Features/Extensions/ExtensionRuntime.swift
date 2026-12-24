import Foundation
import JavaScriptCore

/// Runs extension scripts in an isolated JavaScriptCore context.
///
/// A script registers command handlers with `beacon.registerCommand(id, handler)`. A handler returns an
/// array of items that Beacon shows in the launcher. Each run uses a fresh context, so scripts cannot keep
/// state between runs.
nonisolated enum ExtensionRuntime {
    static func runCommand(_ commandID: String, in installedExtension: InstalledExtension) throws -> [ExtensionItem] {
        let source: String
        do {
            source = try String(contentsOf: installedExtension.scriptURL, encoding: .utf8)
        } catch {
            throw ExtensionError.script("Could not read \(installedExtension.manifest.main).")
        }
        return try runCommand(commandID, source: source, sourceURL: installedExtension.scriptURL)
    }

    static func runCommand(_ commandID: String, source: String, sourceURL: URL? = nil) throws -> [ExtensionItem] {
        guard let context = JSContext() else {
            throw ExtensionError.script("Could not create a JavaScript context.")
        }
        var exceptionMessage: String?
        context.exceptionHandler = { _, exception in
            exceptionMessage = exception?.toString() ?? "Unknown error"
        }

        var handlers: [String: JSValue] = [:]
        let registerCommand: @convention(block) (String, JSValue) -> Void = { id, handler in
            handlers[id] = handler
        }
        installAPI(in: context, registerCommand: registerCommand)

        context.evaluateScript(source, withSourceURL: sourceURL)
        if let exceptionMessage { throw ExtensionError.script(exceptionMessage) }

        guard let handler = handlers[commandID], handler.isObject else {
            throw ExtensionError.commandNotFound(commandID)
        }
        let result = handler.call(withArguments: [])
        if let exceptionMessage { throw ExtensionError.script(exceptionMessage) }
        guard let result, !result.isUndefined, !result.isNull else { return [] }

        let json = context.objectForKeyedSubscript("JSON")
        guard let encoded = json?.invokeMethod("stringify", withArguments: [result])?.toString(),
              let data = encoded.data(using: .utf8) else {
            throw ExtensionError.invalidResult("The command result could not be encoded.")
        }
        do {
            return try JSONDecoder().decode([ExtensionItem].self, from: data)
        } catch {
            throw ExtensionError.invalidResult(String(describing: error))
        }
    }

    private static func installAPI(
        in context: JSContext,
        registerCommand: @escaping @convention(block) (String, JSValue) -> Void
    ) {
        let beacon = JSValue(newObjectIn: context)!
        beacon.setObject(registerCommand, forKeyedSubscript: "registerCommand" as NSString)
        beacon.setObject(
            FileManager.default.homeDirectoryForCurrentUser.path,
            forKeyedSubscript: "homeDirectory" as NSString
        )

        let fileExists: @convention(block) (String) -> Bool = { path in
            FileManager.default.fileExists(atPath: expandingTilde(in: path))
        }
        beacon.setObject(fileExists, forKeyedSubscript: "fileExists" as NSString)

        let readFile: @convention(block) (String) -> Any = { path in
            (try? String(contentsOfFile: expandingTilde(in: path), encoding: .utf8)) ?? NSNull()
        }
        beacon.setObject(readFile, forKeyedSubscript: "readFile" as NSString)

        let querySQLite: @convention(block) (String, String) -> Any = { path, sql in
            do {
                return try SQLiteReader.query(path: expandingTilde(in: path), sql: sql)
            } catch {
                if let context = JSContext.current() {
                    context.exception = JSValue(newErrorFromMessage: error.localizedDescription, in: context)
                }
                return NSNull()
            }
        }
        beacon.setObject(querySQLite, forKeyedSubscript: "querySQLite" as NSString)
        context.setObject(beacon, forKeyedSubscript: "beacon" as NSString)

        let log: @convention(block) () -> Void = {
            let message = (JSContext.currentArguments() as? [JSValue] ?? []).map { $0.toString() ?? "" }
            print("[Beacon extension]", message.joined(separator: " "))
        }
        let console = JSValue(newObjectIn: context)!
        for name in ["log", "info", "warn", "error"] {
            console.setObject(log, forKeyedSubscript: name as NSString)
        }
        context.setObject(console, forKeyedSubscript: "console" as NSString)
    }

    static func expandingTilde(in path: String) -> String {
        guard path == "~" || path.hasPrefix("~/") else { return path }
        return FileManager.default.homeDirectoryForCurrentUser.path + path.dropFirst()
    }
}
