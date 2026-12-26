import CryptoKit
import Foundation
@testable import Beacon

/// A repository and a folder of installed extensions. Keep it in a property of the suite: the files are deleted
/// together with it.
final class ExtensionSandbox: Sendable {
    let root: URL
    private let repositoryURL: URL
    private let installedDirectory: URL

    var settingsDirectory: URL { root.appending(path: "ExtensionSettings") }

    init() throws {
        root = try temporaryDirectory()
        repositoryURL = root.appending(path: "repository", directoryHint: .isDirectory)
        installedDirectory = root.appending(path: "installed", directoryHint: .isDirectory)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @MainActor
    func makeManager() -> ExtensionManager {
        ExtensionManager(directory: installedDirectory, repositoryURL: repositoryURL)
    }

    @MainActor
    func installedManager(
        _ manifest: ExtensionManifest = .recentItems(),
        script: String = ExtensionScript.recentItems
    ) throws -> ExtensionManager {
        try install(manifest, script: script)
        let manager = makeManager()
        manager.loadInstalledExtensions()
        return manager
    }

    func install(_ manifest: ExtensionManifest, script: String = ExtensionScript.recentItems) throws {
        try write(manifest, script: script, to: installedDirectory.appending(path: manifest.id, directoryHint: .isDirectory))
    }

    func publish(_ manifest: ExtensionManifest, asExtension catalogID: String? = nil) throws {
        let id = catalogID ?? manifest.id
        let folder = try publishFiles(of: manifest, script: ExtensionScript.recentItems, asExtension: id)
        let permissions = try manifest.permissions.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }
        try publishCatalog("""
            { "extensions": [
              {
                "id": "\(id)", "name": "\(manifest.name)", "description": "", "version": "\(manifest.version)",
                "permissions": \(permissions ?? "null"),
                "sha256": {
                  "manifest": "\(try sha256(of: folder.appending(path: "manifest.json")))",
                  "main": "\(try sha256(of: folder.appending(path: manifest.main)))"
                }
              }
            ] }
            """)
    }

    @discardableResult
    func publishFiles(of manifest: ExtensionManifest, script: String, asExtension id: String) throws -> URL {
        let folder = repositoryURL.appending(path: "extensions/\(id)", directoryHint: .isDirectory)
        try write(manifest, script: script, to: folder)
        return folder
    }

    func publishCatalog(_ json: String) throws {
        try json.write(to: repositoryURL.appending(path: "catalog.json"), atomically: true, encoding: .utf8)
    }

    private func write(_ manifest: ExtensionManifest, script: String, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(manifest).write(to: folder.appending(path: "manifest.json"))
        try script.write(to: folder.appending(path: manifest.main), atomically: true, encoding: .utf8)
    }

    private func sha256(of url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).hexadecimalText
    }
}
