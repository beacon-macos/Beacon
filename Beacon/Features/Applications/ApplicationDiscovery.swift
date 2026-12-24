import Foundation

/// Finds applications on disk. Runs off the main actor because it walks whole folders.
nonisolated enum ApplicationDiscovery {
    private static var searchedFolders: [URL] {
        [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            URL(filePath: "/System/Applications", directoryHint: .isDirectory),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory)
        ]
    }

    @Sendable static func installedApplicationURLs() -> [URL] {
        var urlsByPath: [String: URL] = [:]
        for folder in searchedFolders {
            for url in applicationURLs(in: folder) {
                urlsByPath[url.standardizedFileURL.path] = url
            }
        }
        return urlsByPath.values.sorted {
            name(of: $0).localizedStandardCompare(name(of: $1)) == .orderedAscending
        }
    }

    static func containsNewApplication(in urls: [URL], indexedPaths: Set<String>) -> Bool {
        urls.contains { !indexedPaths.contains($0.standardizedFileURL.path) }
    }

    private static func applicationURLs(in folder: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isApplicationKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        return enumerator.compactMap { $0 as? URL }.filter {
            $0.pathExtension.caseInsensitiveCompare("app") == .orderedSame
        }
    }

    private static func name(of url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }
}
