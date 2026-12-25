import Foundation

nonisolated struct InstalledApplication: Equatable, Sendable {
    let url: URL
    var modificationDate: Date?

    var id: String {
        url.standardizedFileURL.path
    }

    var name: String {
        url.deletingPathExtension().lastPathComponent
    }
}

nonisolated enum ApplicationDiscovery {
    private static var searchedFolders: [URL] {
        [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            URL(filePath: "/System/Applications", directoryHint: .isDirectory),
            URL(filePath: "/System/Library/CoreServices/Applications", directoryHint: .isDirectory),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory)
        ]
    }

    private static let finderURL = URL(
        filePath: "/System/Library/CoreServices/Finder.app",
        directoryHint: .isDirectory
    )

    @Sendable static func installedApplications() -> [InstalledApplication] {
        applications(in: searchedFolders, and: [finderURL])
    }

    static func applications(in folders: [URL], and applicationURLs: [URL] = []) -> [InstalledApplication] {
        var applicationsByID: [String: InstalledApplication] = [:]
        for application in folders.flatMap(applications) + applicationURLs.map(application) {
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
                applications.append(application(at: url))
            }
        }
        return applications
    }

    private static func application(at url: URL) -> InstalledApplication {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return InstalledApplication(url: url, modificationDate: values?.contentModificationDate)
    }
}
