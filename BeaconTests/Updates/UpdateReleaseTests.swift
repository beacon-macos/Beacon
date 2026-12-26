import CryptoKit
import Foundation
import Testing
@testable import Beacon

struct UpdateReleaseTests {

    @Test func releaseUsesTheTaggedArchiveItsDigestAndSignature() throws {
        let release = try Updater.release(from: ReleaseFixture.feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.dmg", "sha256:00"),
            ("Beacon-v1.5.0.zip", "sha256:ABC123"),
            ("Beacon-v1.5.0.zip.sig", "sha256:01")
        ]))
        #expect(release.version == "1.5.0")
        #expect(release.pageURL == URL(string: "https://github.com/dhkey/Beacon/releases/tag/v1.5.0"))
        // The feed's own addresses point to example.com and are ignored.
        #expect(release.archive == Updater.Release.Archive(
            url: URL(string: "https://github.com/dhkey/Beacon/releases/download/v1.5.0/Beacon-v1.5.0.zip")!,
            sha256: "abc123",
            signatureURL: URL(string: "https://github.com/dhkey/Beacon/releases/download/v1.5.0/Beacon-v1.5.0.zip.sig")!
        ))

        let unsigned = try Updater.release(from: ReleaseFixture.feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.zip", "sha256:00"),
            ("Beacon-v1.5.0.dmg.sig", "sha256:01")
        ]))
        #expect(unsigned.archive != nil)
        #expect(unsigned.archive?.signatureURL == nil)

        let withoutDigest = try Updater.release(from: ReleaseFixture.feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.zip", nil)
        ]))
        #expect(withoutDigest.archive == nil)
        #expect(try Updater.release(from: ReleaseFixture.feed(tag: "v1.5.0", assets: [])).archive == nil)
    }

    @Test func embeddedSigningKeysAreValid() throws {
        for publicKey in Updater.signingPublicKeys {
            let data = try #require(Data(base64Encoded: publicKey), "\(publicKey)")
            #expect(throws: Never.self, "\(publicKey)") {
                try Curve25519.Signing.PublicKey(rawRepresentation: data)
            }
        }
    }

    @Test func signatureIsCheckedAgainstEveryTrustedKey() throws {
        let archive = Data("archive".utf8)
        let signature = try ReleaseFixture.signingKey.signature(for: archive).base64EncodedData()
        let publicKey = ReleaseFixture.publicKey(of: ReleaseFixture.signingKey)
        let otherPublicKey = ReleaseFixture.publicKey(of: Curve25519.Signing.PrivateKey())

        for publicKeys in [[publicKey], [otherPublicKey, publicKey], ["not a key", publicKey]] {
            #expect(throws: Never.self) {
                try Updater.verify(archive, signature: signature, publicKeys: publicKeys)
            }
        }
        #expect(throws: Never.self) {
            try Updater.verify(archive, signature: signature + Data("\n".utf8), publicKeys: [publicKey])
        }
        for publicKeys in [[], [otherPublicKey], ["not a key"]] {
            #expect(throws: UpdateError.invalidReleaseSignature) {
                try Updater.verify(archive, signature: signature, publicKeys: publicKeys)
            }
        }
    }

    @Test func downloadsStopAtTheSizeLimit() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = Data("0123456789".utf8)
        let fileURL = directory.appending(path: "file")
        try data.write(to: fileURL)

        #expect(try await Updater.download(fileURL, limit: 10, session: .shared) == data)
        await #expect(throws: UpdateError.tooLarge) {
            try await Updater.download(fileURL, limit: 9, session: .shared)
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UnannouncedResponse.self]
        let session = URLSession(configuration: configuration)
        let url = try #require(URL(string: "https://example.com/file"))
        #expect(try await Updater.download(url, limit: 10, session: session) == UnannouncedResponse.body)
        await #expect(throws: UpdateError.tooLarge) {
            try await Updater.download(url, limit: 9, session: session)
        }
    }
}

private final class UnannouncedResponse: URLProtocol {
    static let body = Data("0123456789".utf8)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
