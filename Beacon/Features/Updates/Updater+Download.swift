import Foundation

extension Updater {
    nonisolated enum DownloadLimit {
        static let feed = 2_000_000
        static let archive = 100_000_000
        static let signature = 1_000
    }

    /// Stops once the response exceeds `limit` bytes, even when the server announced a smaller size or none.
    @concurrent
    nonisolated static func download(_ url: URL, limit: Int, session: URLSession) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (bytes, response) = try await session.bytes(for: request)
            defer { bytes.task.cancel() }
            if let response = response as? HTTPURLResponse, response.statusCode != 200 {
                throw UpdateError.download("GitHub returned HTTP \(response.statusCode).")
            }
            guard response.expectedContentLength <= limit else { throw UpdateError.tooLarge }

            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw UpdateError.tooLarge }
                data.append(byte)
            }
            return data
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.download(error.localizedDescription)
        }
    }
}
