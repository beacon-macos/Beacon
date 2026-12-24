import Foundation

extension Updater {
    nonisolated struct Release: Equatable, Sendable {
        struct Archive: Equatable, Sendable {
            let url: URL
            let sha256: String
            /// The `Beacon-vX.Y.Z.zip.sig` asset, or `nil` when the release is not signed.
            let signatureURL: URL?
        }

        let version: String
        let pageURL: URL
        /// The `Beacon-vX.Y.Z.zip` asset, or `nil` when it has not been uploaded yet or has no digest.
        let archive: Archive?
    }

    /// Builds the download addresses from the tag instead of reading them from the feed, so that updates only ever
    /// come from Beacon's own releases.
    nonisolated static func release(from data: Data, downloadsURL: URL = Updater.downloadsURL) throws -> Release {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let feed = try decoder.decode(Feed.self, from: data)
        let version = feed.tagName.hasPrefix("v") ? String(feed.tagName.dropFirst()) : feed.tagName
        let archiveName = "Beacon-\(feed.tagName).zip"
        let signatureName = "\(archiveName).sig"
        let releaseDownloadsURL = downloadsURL.appending(path: feed.tagName)
        let archive = feed.assets.first { $0.name == archiveName }.flatMap { asset in
            asset.digest.flatMap { digest -> Release.Archive? in
                guard digest.hasPrefix("sha256:") else { return nil }
                return Release.Archive(
                    url: releaseDownloadsURL.appending(path: archiveName),
                    sha256: String(digest.dropFirst(7)).lowercased(),
                    signatureURL: feed.assets.contains { $0.name == signatureName }
                        ? releaseDownloadsURL.appending(path: signatureName)
                        : nil
                )
            }
        }
        return Release(version: version, pageURL: feed.htmlUrl, archive: archive)
    }

    private nonisolated struct Feed: Decodable {
        struct Asset: Decodable {
            let name: String
            let digest: String?
        }

        let tagName: String
        let htmlUrl: URL
        let assets: [Asset]
    }
}
