import CryptoKit
import Foundation
import Observation

/// Installs extensions from the Beacon extension repository and keeps track of the installed ones.
///
/// The repository contains a `catalog.json` file and an `extensions` folder with one folder per extension,
/// named after the extension identifier, that holds its `manifest.json` and script.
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
        let icon: ExtensionIcon?
        let isInstalled: Bool
        /// What the installed version may do, or what the version in the catalog may do if it can be installed.
        let permissions: ExtensionPermissions
        /// The permissions that an available update asks for and the installed version does not have.
        var addedPermissions: Set<String> = []

        /// Whether the person has to see the permissions before this version is installed.
        var needsApproval: Bool { !isInstalled || !addedPermissions.isEmpty }
    }

    /// Extensions are a few kilobytes; anything this large is not one.
    private nonisolated static let maximumDownloadSize = 1_000_000

    nonisolated static let repositoryName = "dhkey/extensions"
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
    private let repositoryURL: URL
    private let session: URLSession

    init(
        directory: URL = ExtensionManager.defaultDirectory,
        repositoryURL: URL = ExtensionManager.repositoryURL,
        session: URLSession = .shared
    ) {
        self.directory = directory
        self.repositoryURL = repositoryURL
        self.session = session
    }

    func installedExtension(withID id: String) -> InstalledExtension? {
        installed.first { $0.id == id }
    }

    func isUpdateAvailable(for id: String) -> Bool {
        guard let installedVersion = installedExtension(withID: id)?.manifest.version,
              let catalogVersion = catalog.first(where: { $0.id == id })?.version else { return false }
        return catalogVersion.isNewerVersion(than: installedVersion)
    }

    var listings: [Listing] {
        let catalogListings = catalog.map { entry in
            let manifest = installedExtension(withID: entry.id)?.manifest
            let isUpdateAvailable = isUpdateAvailable(for: entry.id)
            let installedPermissions = manifest?.permissions ?? ExtensionPermissions()
            let catalogPermissions = entry.permissions ?? ExtensionPermissions()
            return Listing(
                id: entry.id,
                name: manifest?.name ?? entry.name,
                description: manifest?.description ?? entry.description,
                version: manifest?.version ?? entry.version,
                icon: manifest?.icon ?? entry.icon,
                isInstalled: manifest != nil,
                permissions: manifest == nil || isUpdateAvailable ? catalogPermissions : installedPermissions,
                addedPermissions: isUpdateAvailable ? catalogPermissions.added(to: installedPermissions) : []
            )
        }
        let catalogIDs = Set(catalog.map(\.id))
        let installedOnlyListings = installed
            .filter { !catalogIDs.contains($0.id) }
            .map { installedExtension in
                let manifest = installedExtension.manifest
                return Listing(
                    id: manifest.id,
                    name: manifest.name,
                    description: manifest.description,
                    version: manifest.version,
                    icon: manifest.icon,
                    isInstalled: true,
                    permissions: manifest.permissions ?? ExtensionPermissions()
                )
            }
        return catalogListings + installedOnlyListings
    }

    func loadInstalledExtensions() {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        installed = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "manifest.json")),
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
            // The catalog entry is what the person saw, so exactly the files it describes are installed.
            guard let entry = catalog.first(where: { $0.id == id }), let digests = entry.sha256 else {
                throw ExtensionError.download("“\(id)” is not in the extension catalog.")
            }
            let folderURL = repositoryURL.appending(path: "extensions/\(id)", directoryHint: .isDirectory)
            let manifestData = try await download(folderURL.appending(path: "manifest.json"), sha256: digests.manifest)
            let manifest: ExtensionManifest
            do {
                manifest = try JSONDecoder().decode(ExtensionManifest.self, from: manifestData)
            } catch {
                throw ExtensionError.invalidManifest("manifest.json could not be read.")
            }
            try manifest.validate()
            guard manifest.id == id else {
                throw ExtensionError.invalidManifest("The manifest identifier “\(manifest.id)” does not match “\(id)”.")
            }
            guard manifest.version == entry.version, manifest.permissions == entry.permissions else {
                throw ExtensionError.invalidManifest("The manifest does not match the catalog.")
            }
            let script = try await download(folderURL.appending(path: manifest.main), sha256: digests.main)
            try store(manifestData: manifestData, script: script, for: manifest)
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
        } catch {
            errorMessage = error.localizedDescription
        }
        loadInstalledExtensions()
    }

    private func store(manifestData: Data, script: Data, for manifest: ExtensionManifest) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let stagingURL = directory.appending(path: ".staging-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: false)
        do {
            try manifestData.write(to: stagingURL.appending(path: "manifest.json"))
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
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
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
