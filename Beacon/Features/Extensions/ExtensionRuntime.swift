import Foundation
import JavaScriptCore

/// Runs extension scripts in an isolated JavaScriptCore context.
///
/// A script registers command handlers with `beacon.registerCommand(id, handler)`. A handler returns an
/// array of items that Beacon shows in the launcher. Each run uses a fresh context, so scripts cannot keep
/// state between runs. `ExtensionAccess` limits what the script can read and what its items can open.
nonisolated enum ExtensionRuntime {
    /// Limits that keep a broken or hostile script from hanging Beacon.
    struct Limits {
        var seconds = 5.0
        var fileSize = 16_000_000
        var resultSize = 4_000_000
        var itemCount = 1_000
    }

    static func runCommand(_ commandID: String, in installedExtension: InstalledExtension) throws -> [ExtensionItem] {
        let source: String
        do {
            source = try String(contentsOf: installedExtension.scriptURL, encoding: .utf8)
        } catch {
            throw ExtensionError.script("Could not read \(installedExtension.manifest.main).")
        }
        return try runCommand(
            commandID,
            source: source,
            sourceURL: installedExtension.scriptURL,
            access: ExtensionAccess(permissions: installedExtension.manifest.permissions ?? ExtensionPermissions())
        )
    }

    static func runCommand(
        _ commandID: String,
        source: String,
        sourceURL: URL? = nil,
        access: ExtensionAccess,
        limits: Limits = Limits()
    ) throws -> [ExtensionItem] {
        guard let context = JSContext(), limitExecutionTime(of: context, to: limits.seconds) else {
            throw ExtensionError.script("Could not create a JavaScript context.")
        }
        // They block the thread or run compiled code, and no extension needs them.
        for name in ["Atomics", "SharedArrayBuffer", "WebAssembly"] {
            context.globalObject.deleteProperty(name)
        }
        var exceptionMessage: String?
        context.exceptionHandler = { _, exception in
            exceptionMessage = exception?.toString() ?? "Unknown error"
        }

        var handlers: [String: JSValue] = [:]
        let registerCommand: @convention(block) (String, JSValue) -> Void = { id, handler in
            handlers[id] = handler
        }
        installAPI(in: context, access: access, limits: limits, registerCommand: registerCommand)

        context.evaluateScript(source, withSourceURL: sourceURL)
        if let exceptionMessage { throw ExtensionError.script(exceptionMessage) }

        guard let handler = handlers[commandID], handler.isObject else {
            throw ExtensionError.commandNotFound(commandID)
        }
        let result = handler.call(withArguments: [])
        if let exceptionMessage { throw ExtensionError.script(exceptionMessage) }
        guard let result, !result.isUndefined, !result.isNull else { return [] }

        let json = context.objectForKeyedSubscript("JSON")
        let encoded = json?.invokeMethod("stringify", withArguments: [result])?.toString()
        if let exceptionMessage { throw ExtensionError.script(exceptionMessage) }
        guard let data = encoded?.data(using: .utf8) else {
            throw ExtensionError.invalidResult("The command result could not be encoded.")
        }
        guard data.count <= limits.resultSize else {
            throw ExtensionError.invalidResult("The command returned too much data.")
        }
        let items: [ExtensionItem]
        do {
            items = Array(try JSONDecoder().decode([ExtensionItem].self, from: data).prefix(limits.itemCount))
        } catch {
            throw ExtensionError.invalidResult(String(describing: error))
        }
        for item in items {
            try access.validate(item.action)
            for option in item.options ?? [] {
                try access.validate(option.action)
            }
        }
        return items
    }

    private static func installAPI(
        in context: JSContext,
        access: ExtensionAccess,
        limits: Limits,
        registerCommand: @escaping @convention(block) (String, JSValue) -> Void
    ) {
        let beacon = JSValue(newObjectIn: context)!
        beacon.setObject(registerCommand, forKeyedSubscript: "registerCommand" as NSString)
        beacon.setObject(access.homeDirectory.path, forKeyedSubscript: "homeDirectory" as NSString)

        // Not limited to declared paths, so extensions can leave out projects that were deleted.
        let fileExists: @convention(block) (String) -> Bool = { path in
            FileManager.default.fileExists(atPath: access.expandingTilde(in: path))
        }
        beacon.setObject(fileExists, forKeyedSubscript: "fileExists" as NSString)

        let readFile: @convention(block) (String) -> Any = { path in
            throwingToScript {
                guard let path = try access.readablePath(path) else { return NSNull() }
                let values = try? URL(filePath: path).resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                // Reading a pipe or a device could block forever.
                guard values?.isRegularFile == true, let size = values?.fileSize, size <= limits.fileSize else {
                    return NSNull()
                }
                return (try? String(contentsOfFile: path, encoding: .utf8)) ?? NSNull()
            }
        }
        beacon.setObject(readFile, forKeyedSubscript: "readFile" as NSString)

        let querySQLite: @convention(block) (String, String) -> Any = { location, sql in
            throwingToScript {
                let location = try SQLiteReader.Location(location)
                guard let path = try access.readablePath(location.path) else {
                    throw SQLiteReader.Failure(errorDescription: "\(location.path) does not exist.")
                }
                return try SQLiteReader.query(
                    SQLiteReader.Location(path: path, isImmutable: location.isImmutable),
                    sql: sql,
                    timeLimit: limits.seconds
                )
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

    /// Turns a Swift error into a JavaScript exception that the script can catch.
    private static func throwingToScript(_ body: () throws -> Any) -> Any {
        do {
            return try body()
        } catch {
            if let context = JSContext.current() {
                context.exception = JSValue(newErrorFromMessage: error.localizedDescription, in: context)
            }
            return NSNull()
        }
    }

    /// JavaScriptCore exports this function without declaring it in a public header, so it is looked up by name.
    /// Without it a script could loop forever, so extensions do not run if it is ever removed.
    private static func limitExecutionTime(of context: JSContext, to seconds: Double) -> Bool {
        typealias SetTimeLimit = @convention(c) (
            JSContextGroupRef?, Double, UnsafeRawPointer?, UnsafeMutableRawPointer?
        ) -> Void
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(defaultHandle, "JSContextGroupSetExecutionTimeLimit"),
              let group = JSContextGetGroup(context.jsGlobalContextRef) else { return false }
        unsafeBitCast(symbol, to: SetTimeLimit.self)(group, seconds, nil, nil)
        return true
    }

    static func expandingTilde(in path: String) -> String {
        guard path == "~" || path.hasPrefix("~/") else { return path }
        return FileManager.default.homeDirectoryForCurrentUser.path + path.dropFirst()
    }
}
