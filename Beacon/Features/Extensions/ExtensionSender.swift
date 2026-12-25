import Foundation

/// Sends data for an extension to the addresses that the person entered in its settings.
nonisolated struct ExtensionSender: Sendable {
    struct Response: Equatable, Sendable {
        let status: Int
        /// The names are lowercase.
        var headers: [String: String] = [:]
        let text: String
    }

    private static let maximumResponseSize = 1_000_000

    let send: @Sendable (_ body: Data, _ settingID: String) async throws -> Response

    /// Posts JSON to the address that belongs to the setting.
    static func posting(to addresses: [String: URL], session: URLSession = .shared) -> ExtensionSender {
        ExtensionSender { body, settingID in
            guard let url = addresses[settingID] else {
                throw ExtensionError.request("The extension has no address for “\(settingID)” in its settings.")
            }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body

            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse, data.count <= maximumResponseSize else {
                throw ExtensionError.request("\(url.host() ?? "The server") sent an answer that Beacon cannot read.")
            }
            var headers: [String: String] = [:]
            for case (let name as String, let value as String) in response.allHeaderFields {
                headers[name.lowercased()] = value
            }
            return Response(status: response.statusCode, headers: headers, text: String(decoding: data, as: UTF8.self))
        }
    }

    /// Waits for the response, because scripts are synchronous. Never call it from the main actor or a task: the
    /// request needs a free thread to finish.
    func waitForResponse(to body: Data, settingID: String, seconds: Double) throws -> Response {
        let outcome = Outcome()
        let task = Task.detached(priority: .userInitiated) {
            do {
                outcome.finish(with: .success(try await send(body, settingID)))
            } catch {
                outcome.finish(with: .failure(error))
            }
        }
        guard let result = outcome.wait(seconds: seconds) else {
            task.cancel()
            throw ExtensionError.request("The answer took too long.")
        }
        return try result.get()
    }

    private final class Outcome: @unchecked Sendable {
        private let semaphore = DispatchSemaphore(value: 0)
        private var result: Result<Response, Error>?

        func finish(with result: Result<Response, Error>) {
            self.result = result
            semaphore.signal()
        }

        func wait(seconds: Double) -> Result<Response, Error>? {
            semaphore.wait(timeout: .now() + seconds) == .success ? result : nil
        }
    }
}
