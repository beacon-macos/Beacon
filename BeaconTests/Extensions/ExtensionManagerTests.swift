import Foundation
import Testing
@testable import Beacon

@MainActor
struct ExtensionManagerTests {
    private let sandbox: ExtensionSandbox

    init() throws {
        sandbox = try ExtensionSandbox()
    }

    @Test func versionsCompareNumerically() {
        #expect("1.10.0".isNewerVersion(than: "1.9.0"))
        #expect("2.0".isNewerVersion(than: "1.9.9"))
        #expect(!"1.0.0".isNewerVersion(than: "1.0.0"))
        #expect(!"1.2.0".isNewerVersion(than: "1.10.0"))
    }

    @Test func managerInstallsUpdatesAndUninstallsExtensions() async throws {
        try sandbox.publish(.recentItems())

        let manager = sandbox.makeManager()
        var changeCount = 0
        manager.onInstalledExtensionsChanged = { changeCount += 1 }

        await manager.refreshCatalog()
        #expect(manager.catalogState == .loaded)
        #expect(manager.catalog.map(\.id) == ["test"])

        await manager.install("test")
        #expect(manager.errorMessage == nil)
        #expect(manager.installed.map(\.id) == ["test"])
        #expect(changeCount == 1)
        #expect(!manager.isUpdateAvailable(for: "test"))

        try sandbox.publish(.recentItems(version: "1.1.0"))
        await manager.refreshCatalog()
        #expect(manager.isUpdateAvailable(for: "test"))
        await manager.install("test")
        #expect(manager.installedExtension(withID: "test")?.manifest.version == "1.1.0")
        #expect(!manager.isUpdateAvailable(for: "test"))

        let restoredManager = sandbox.makeManager()
        restoredManager.loadInstalledExtensions()
        #expect(restoredManager.installed.map(\.manifest.version) == ["1.1.0"])

        manager.uninstall("test")
        #expect(manager.installed.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: manager.directory.path).isEmpty)
    }

    @Test func managerRejectsAManifestThatDoesNotMatchTheCatalog() async throws {
        try sandbox.publish(.recentItems(id: "other"), asExtension: "test")

        let manager = sandbox.makeManager()
        await manager.refreshCatalog()
        await manager.install("test")
        #expect(manager.errorMessage?.contains("does not match") == true)
        await manager.install("../outside")

        #expect(manager.installed.isEmpty)
        #expect(manager.errorMessage != nil)
        #expect(!FileManager.default.fileExists(atPath: sandbox.root.appending(path: "outside").path))
    }

    @Test func filesThatDoNotMatchTheCatalogAreNotInstalled() async throws {
        let manifest = ExtensionManifest(
            id: "test", name: "Test", description: "", version: "1.0.0", main: "main.js",
            commands: [.init(id: "run", title: "Run")]
        )
        try sandbox.publishFiles(of: manifest, script: "changed after review", asExtension: "test")

        let wrongDigest = String(repeating: "0", count: 64)
        for digests in ["", #", "sha256": { "manifest": "\#(wrongDigest)", "main": "\#(wrongDigest)" }"#] {
            try sandbox.publishCatalog(
                #"{ "extensions": [{ "id": "test", "name": "Test", "description": "", "version": "1.0.0"\#(digests) }] }"#
            )
            let manager = sandbox.makeManager()
            await manager.refreshCatalog()
            #expect(manager.catalog.count == 1)

            await manager.install("test")
            #expect(manager.installed.isEmpty)
            #expect(manager.errorMessage != nil)
        }
    }

    @Test func managerReportsAMissingCatalog() async throws {
        let manager = sandbox.makeManager()
        await manager.refreshCatalog()

        guard case .failed = manager.catalogState else {
            Issue.record("Expected the catalog to fail, got \(manager.catalogState)")
            return
        }
    }

    @Test func listingsShowCatalogEntriesThenExtensionsMissingFromTheCatalog() async throws {
        try sandbox.publish(.recentItems(version: "1.1.0"))
        try sandbox.install(.recentItems())
        try sandbox.install(.recentItems(id: "other"))

        let manager = sandbox.makeManager()
        manager.loadInstalledExtensions()
        await manager.refreshCatalog()

        #expect(manager.listings.map(\.id) == ["test", "other"])
        #expect(manager.listings.map(\.version) == ["1.0.0", "1.0.0"])
        #expect(manager.listings.map(\.isInstalled) == [true, true])
        #expect(manager.isUpdateAvailable(for: "test"))
    }

    @Test func updatesPointOutThePermissionsTheyAdd() async throws {
        let manager = try sandbox.installedManager()
        #expect(manager.listings.first?.addedPermissions == [])

        let newPath = "~/Library/Application Support/Editor/recent.json"
        var permissions = ExtensionPermissions.recentItems
        permissions.read = [newPath]
        permissions.hosts.append("example.org")
        try sandbox.publish(.recentItems(version: "1.1.0", permissions: permissions))
        await manager.refreshCatalog()
        #expect(manager.listings.first?.permissions == permissions)
        #expect(manager.listings.first?.addedPermissions == [newPath, "example.org"])

        await manager.install("test")
        #expect(manager.errorMessage == nil)
        #expect(manager.listings.first?.permissions == permissions)
        #expect(manager.listings.first?.addedPermissions == [])
    }
}
