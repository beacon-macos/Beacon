import Foundation

extension Updater {
    nonisolated struct Release: Equatable, Sendable {
        struct Archive: Equatable, Sendable {
            let url: URL
            let sha256: String
        }

        let version: String
        let pageURL: URL
        /// The `Beacon-vX.Y.Z.zip` asset, or `nil` when it has not been uploaded yet or has no digest.
        let archive: Archive?
    }

    nonisolated static func release(from data: Data) throws -> Release {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let feed = try decoder.decode(Feed.self, from: data)
        let version = feed.tagName.hasPrefix("v") ? String(feed.tagName.dropFirst()) : feed.tagName
        let archive = feed.assets.first { $0.name == "Beacon-\(feed.tagName).zip" }.flatMap { asset in
            asset.digest.flatMap { digest -> Release.Archive? in
                guard digest.hasPrefix("sha256:") else { return nil }
                return Release.Archive(url: asset.browserDownloadUrl, sha256: String(digest.dropFirst(7)).lowercased())
            }
        }
        return Release(version: version, pageURL: feed.htmlUrl, archive: archive)
    }

    private nonisolated struct Feed: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadUrl: URL
            let digest: String?
        }

        let tagName: String
        let htmlUrl: URL
        let assets: [Asset]
    }
}
