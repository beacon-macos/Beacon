import Foundation

/// An application found on disk.
nonisolated struct InstalledApplication: Equatable, Sendable {
    let url: URL
    /// Changes when the application is updated, so its icon can be loaded again.
    var modificationDate: Date?

    /// The standardized path of the application.
    var id: String {
        url.standardizedFileURL.path
    }

    var name: String {
        url.deletingPathExtension().lastPathComponent
    }
}

/// Finds applications on disk. Runs off the main actor because it walks whole folders.
nonisolated enum ApplicationDiscovery {
    private static var searchedFolders: [URL] {
        [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            URL(filePath: "/System/Applications", directoryHint: .isDirectory),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory)
        ]
    }

    @Sendable static func installedApplications() -> [InstalledApplication] {
        applications(in: searchedFolders)
    }

    static func applications(in folders: [URL]) -> [InstalledApplication] {
        var applicationsByID: [String: InstalledApplication] = [:]
        for application in folders.flatMap(applications) {
            applicationsByID[application.id] = application
        }
        return applicationsByID.values.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// Includes applications with the hidden flag, because macOS sets it on the link to Safari in `/Applications`.
    /// Names that start with a dot are skipped: they belong to installers and updaters.
    private static func applications(in folder: URL) -> [InstalledApplication] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsPackageDescendants
        ) else { return [] }

        var applications: [InstalledApplication] = []
        for case let url as URL in enumerator {
            if url.lastPathComponent.hasPrefix(".") {
                // After a file, this would skip the next folder instead.
                if url.hasDirectoryPath {
                    enumerator.skipDescendants()
                }
            } else if url.pathExtension.caseInsensitiveCompare("app") == .orderedSame {
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
                applications.append(
                    InstalledApplication(url: url, modificationDate: values?.contentModificationDate)
                )
            }
        }
        return applications
    }
}
