import Foundation

extension Updater {
    nonisolated struct Release: Equatable, Sendable {
        struct Archive: Equatable, Sendable {
            let url: URL
            let sha256: String
            let signatureURL: URL?
        }

        let version: String
        let pageURL: URL
        let archive: Archive?
    }

    /// Builds the download addresses from the tag instead of reading them from the feed, so that updates only ever
    /// come from Beacon's own releases.
    nonisolated static func release(from data: Data, downloadsURL: URL = Updater.downloadsURL) throws -> Release {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let feed = try decoder.decode(Feed.self, from: data)
        let version = feed.tagName.hasPrefix("v") ? String(feed.tagName.dropFirst()) : feed.tagName
        return Release(version: version, pageURL: feed.htmlUrl, archive: archive(in: feed, downloadsURL: downloadsURL))
    }

    private nonisolated static func archive(in feed: Feed, downloadsURL: URL) -> Release.Archive? {
        let archiveName = "Beacon-\(feed.tagName).zip"
        let signatureName = "\(archiveName).sig"
        let digestPrefix = "sha256:"
        guard let digest = feed.assets.first(where: { $0.name == archiveName })?.digest,
              digest.hasPrefix(digestPrefix) else { return nil }

        let releaseDownloadsURL = downloadsURL.appending(path: feed.tagName)
        let hasSignature = feed.assets.contains { $0.name == signatureName }
        return Release.Archive(
            url: releaseDownloadsURL.appending(path: archiveName),
            sha256: digest.dropFirst(digestPrefix.count).lowercased(),
            signatureURL: hasSignature ? releaseDownloadsURL.appending(path: signatureName) : nil
        )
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
