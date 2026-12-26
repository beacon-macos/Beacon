import CryptoKit
import Foundation
import Observation

@MainActor
@Observable
final class ExtensionManager {
    enum CatalogState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)

        var errorMessage: String? {
            guard case .failed(let message) = self else { return nil }
            return "Couldn’t load the extension catalog. \(message)"
        }
    }

    struct Listing: Hashable, Identifiable {
        let id: String
        let name: String
        let description: String
        let version: String
        var icon: ExtensionIcon?
        let isInstalled: Bool
        var permissions: ExtensionPermissions
        var addedPermissions: Set<String> = []

        var needsApproval: Bool { !isInstalled || !addedPermissions.isEmpty }
    }

    private nonisolated static let maximumDownloadSize = 1_000_000
    private nonisolated static let manifestFileName = "manifest.json"

    nonisolated static let repositoryName = "dhkey/beacon-extensions"
    nonisolated static let repositoryURL = URL(string: "https://raw.githubusercontent.com/\(repositoryName)/master/")!

    nonisolated static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Beacon/Extensions", directoryHint: .isDirectory)
    }

    private(set) var installed: [InstalledExtension] = []
    private(set) var catalog: [ExtensionCatalog.Entry] = []
    private(set) var catalogState = CatalogState.idle
    private(set) var busyExtensionIDs: Set<String> = []
    private(set) var errorMessage: String?

    var onInstalledExtensionsChanged: (() -> Void)?

    let directory: URL
    let settings: ExtensionSettings
    private let repositoryURL: URL
    private let session: URLSession

    init(
        directory: URL = ExtensionManager.defaultDirectory,
        repositoryURL: URL = ExtensionManager.repositoryURL,
        session: URLSession = .shared
    ) {
        self.directory = directory
        // Next to the extensions, because an update replaces the folder of its extension.
        settings = ExtensionSettings(
            directory: directory.deletingLastPathComponent()
                .appending(path: "ExtensionSettings", directoryHint: .isDirectory)
        )
        self.repositoryURL = repositoryURL
        self.session = session
    }

    func installedExtension(withID id: String) -> InstalledExtension? {
        installed.first { $0.id == id }
    }

    private func catalogEntry(withID id: String) -> ExtensionCatalog.Entry? {
        catalog.first { $0.id == id }
    }

    func isUpdateAvailable(for id: String) -> Bool {
        guard let installedVersion = installedExtension(withID: id)?.manifest.version,
              let catalogVersion = catalogEntry(withID: id)?.version else { return false }
        return catalogVersion.isNewerVersion(than: installedVersion)
    }

    var listings: [Listing] {
        let catalogIDs = Set(catalog.map(\.id))
        let installedOnly = installed.filter { !catalogIDs.contains($0.id) }
        return catalog.map(listing) + installedOnly.map(Listing.init)
    }

    private func listing(for entry: ExtensionCatalog.Entry) -> Listing {
        guard let installedExtension = installedExtension(withID: entry.id) else { return Listing(entry) }
        var listing = Listing(installedExtension)
        listing.icon = listing.icon ?? entry.icon
        if isUpdateAvailable(for: entry.id) {
            let updatedPermissions = entry.permissions ?? ExtensionPermissions()
            listing.addedPermissions = updatedPermissions.added(to: installedExtension.permissions)
            listing.permissions = updatedPermissions
        }
        return listing
    }

    func loadInstalledExtensions() {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        installed = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: Self.manifestFileName)),
                  let manifest = try? JSONDecoder().decode(ExtensionManifest.self, from: data),
                  (try? manifest.validate()) != nil,
                  manifest.id == folder.lastPathComponent else { return nil }
            return InstalledExtension(manifest: manifest, directory: folder)
        }
        .sorted { $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending }
        onInstalledExtensionsChanged?()
    }

    func refreshCatalog() async {
        guard catalogState != .loading else { return }
        catalogState = .loading
        do {
            let data = try await download(repositoryURL.appending(path: "catalog.json"))
            catalog = try JSONDecoder().decode(ExtensionCatalog.self, from: data).extensions
                .filter { ExtensionManifest.isValidIdentifier($0.id) }
            catalogState = .loaded
        } catch {
            catalogState = .failed(error.localizedDescription)
        }
    }

    func install(_ id: String) async {
        guard ExtensionManifest.isValidIdentifier(id), !busyExtensionIDs.contains(id) else { return }
        busyExtensionIDs.insert(id)
        errorMessage = nil
        defer { busyExtensionIDs.remove(id) }

        do {
            try await downloadAndStore(id)
            loadInstalledExtensions()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func uninstall(_ id: String) {
        guard let installedExtension = installedExtension(withID: id) else { return }
        errorMessage = nil
        do {
            try FileManager.default.removeItem(at: installedExtension.directory)
            settings.removeAll(ofExtension: id)
        } catch {
            errorMessage = error.localizedDescription
        }
        loadInstalledExtensions()
    }

    private func downloadAndStore(_ id: String) async throws {
        // The catalog entry is what the person saw, so exactly the files it describes are installed.
        guard let entry = catalogEntry(withID: id), let digests = entry.sha256 else {
            throw ExtensionError.download("“\(id)” is not in the extension catalog.")
        }
        let folderURL = repositoryURL.appending(path: "extensions/\(id)", directoryHint: .isDirectory)
        let manifestData = try await download(
            folderURL.appending(path: Self.manifestFileName), sha256: digests.manifest
        )
        let manifest = try Self.manifest(from: manifestData, matching: entry)
        let script = try await download(folderURL.appending(path: manifest.main), sha256: digests.main)
        try store(manifestData: manifestData, script: script, for: manifest)
    }

    private static func manifest(from data: Data, matching entry: ExtensionCatalog.Entry) throws -> ExtensionManifest {
        guard let manifest = try? JSONDecoder().decode(ExtensionManifest.self, from: data) else {
            throw ExtensionError.invalidManifest("\(manifestFileName) could not be read.")
        }
        try manifest.validate()
        guard manifest.id == entry.id else {
            throw ExtensionError.invalidManifest(
                "The manifest identifier “\(manifest.id)” does not match “\(entry.id)”."
            )
        }
        guard manifest.version == entry.version, manifest.permissions == entry.permissions else {
            throw ExtensionError.invalidManifest("The manifest does not match the catalog.")
        }
        return manifest
    }

    private func store(manifestData: Data, script: Data, for manifest: ExtensionManifest) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let stagingURL = directory.appending(path: ".staging-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: false)
        do {
            try manifestData.write(to: stagingURL.appending(path: Self.manifestFileName))
            try script.write(to: stagingURL.appending(path: manifest.main))

            let destinationURL = directory.appending(path: manifest.id, directoryHint: .isDirectory)
            if fileManager.fileExists(atPath: destinationURL.path) {
                _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagingURL)
            } else {
                try fileManager.moveItem(at: stagingURL, to: destinationURL)
            }
        } catch {
            try? fileManager.removeItem(at: stagingURL)
            throw error
        }
    }

    private func download(_ url: URL, sha256: String) async throws -> Data {
        let data = try await download(url)
        let digest = SHA256.hash(data: data).hexadecimalText
        guard digest == sha256 else {
            throw ExtensionError.download(
                "\(url.lastPathComponent) is not the reviewed version. Try again in a few minutes."
            )
        }
        return data
    }

    private func download(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ExtensionError.download(error.localizedDescription)
        }
        if let response = response as? HTTPURLResponse, response.statusCode != 200 {
            throw ExtensionError.download("\(url.lastPathComponent) returned HTTP \(response.statusCode).")
        }
        guard data.count <= Self.maximumDownloadSize else {
            throw ExtensionError.download("\(url.lastPathComponent) is too large.")
        }
        return data
    }
}

extension ExtensionManager.Listing {
    init(_ entry: ExtensionCatalog.Entry) {
        self.init(
            id: entry.id,
            name: entry.name,
            description: entry.description,
            version: entry.version,
            icon: entry.icon,
            isInstalled: false,
            permissions: entry.permissions ?? ExtensionPermissions()
        )
    }

    init(_ installedExtension: InstalledExtension) {
        let manifest = installedExtension.manifest
        self.init(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            icon: manifest.icon,
            isInstalled: true,
            permissions: installedExtension.permissions
        )
    }
}
