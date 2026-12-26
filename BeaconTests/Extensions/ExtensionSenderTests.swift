import Foundation
import Testing
@testable import Beacon

@Suite(.serialized)
struct ExtensionSenderTests {
    private static let address = "https://hook.example.com/secret"

    @Test func scriptsPostJSONAndReadTheResponse() throws {
        let sender = ExtensionSender { body, settingID in
            let text = settingID + String(decoding: body, as: UTF8.self)
            return .init(status: 201, headers: ["x-kind": "echo"], text: text)
        }
        let items = try run(query: "Hi", permissions: ExtensionPermissions(send: true), sender: sender)
        #expect(items.map(\.title) == [#"201 echo webhook{"query":"Hi"}"#])
    }

    @Test func requestsNeedThePermission() {
        let sender = ExtensionSender { _, _ in .init(status: 200, text: "") }
        #expect(throws: ExtensionError.self) {
            try run(query: "Hi", permissions: ExtensionPermissions(), sender: sender)
        }
        #expect(throws: ExtensionError.self) {
            try run(query: "Hi", permissions: ExtensionPermissions(send: true), sender: nil)
        }
    }

    @Test(.timeLimit(.minutes(1))) func slowRequestsAreStopped() {
        let sender = ExtensionSender { _, _ in
            try await Task.sleep(for: .seconds(600))
            return .init(status: 200, text: "")
        }
        #expect(throws: ExtensionError.self) {
            try run(
                query: "Hi",
                permissions: ExtensionPermissions(send: true),
                sender: sender,
                limits: ExtensionRuntime.Limits(requestSeconds: 0.1)
            )
        }
    }

    @Test func requestsGoOnlyToTheAddressOfTheSettingAndHaveTheSecret() async throws {
        let sender = ExtensionSender.posting(
            with: [.webhook, .token],
            values: ["webhook": Self.address, "token": "s3cret"],
            session: StubProtocol.session { request in
                #expect(request.httpMethod == "POST")
                #expect(request.url?.absoluteString == Self.address)
                #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
                #expect(request.value(forHTTPHeaderField: "X-Token") == "s3cret")
                return (422, ["X-Kind": "Echo"], "Hi!")
            }
        )
        #expect(try await sender.send(Data("{}".utf8), "webhook")
            == .init(status: 422, headers: ["x-kind": "Echo"], text: "Hi!"))
        for settingID in ["token", "other"] {
            await #expect(throws: ExtensionError.self) { try await sender.send(Data("{}".utf8), settingID) }
        }
    }

    @Test func secretsStayWithTheirServerAfterARedirect() {
        let redirection = ExtensionSender.Redirection(secretHeaders: ["X-Token"])
        func secret(afterRedirectTo target: String) -> String? {
            var request = URLRequest(url: URL(string: target)!)
            request.setValue("s3cret", forHTTPHeaderField: "X-Token")
            return redirection.request(request, redirectedFrom: URL(string: Self.address))
                .value(forHTTPHeaderField: "X-Token")
        }
        #expect(secret(afterRedirectTo: "https://hook.example.com/next") == "s3cret")
        #expect(secret(afterRedirectTo: "https://elsewhere.example.org/") == nil)
    }

    // MARK: - Helpers

    private func run(
        query: String,
        permissions: ExtensionPermissions,
        sender: ExtensionSender?,
        limits: ExtensionRuntime.Limits = ExtensionRuntime.Limits()
    ) throws -> [ExtensionItem] {
        try ExtensionRuntime.runCommand(
            "run",
            source: """
                beacon.registerCommand("run", (query) => {
                  const { status, headers, text } = beacon.post("webhook", { query });
                  const title = `${status} ${headers["x-kind"]} ${text}`;
                  return [{ title, action: { type: "copy", text } }];
                });
                """,
            query: query,
            access: ExtensionAccess(permissions: permissions),
            sender: sender,
            limits: limits
        )
    }
}

/// Answers requests without the network. The tests that use it run one after another.
private final class StubProtocol: URLProtocol, @unchecked Sendable {
    typealias Response = (status: Int, headers: [String: String], body: String)
    nonisolated(unsafe) private static var respond: ((URLRequest) -> Response)?

    static func session(respond: @escaping (URLRequest) -> Response) -> URLSession {
        self.respond = respond
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let response = Self.respond?(request), let url = request.url else { return }
        let httpResponse = HTTPURLResponse(
            url: url, statusCode: response.status, httpVersion: nil, headerFields: response.headers
        )!
        client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(response.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
