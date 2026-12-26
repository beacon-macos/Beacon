import Foundation
import Testing
@testable import Beacon

@MainActor
struct UpdateInstallationTests {

    @Test func automaticUpdateIsPreparedAndReplacesTheApplication() async throws {
        let fixture = try ReleaseFixture()
        defer { fixture.cleanUp() }
        try fixture.publish(version: "1.5.0")
        let updater = fixture.makeUpdater()
        var preparedCount = 0
        updater.onUpdatePrepared = { preparedCount += 1 }
        updater.automaticallyInstallsUpdates = true

        await updater.checkForUpdates()
        #expect(updater.phase == .ready)
        #expect(preparedCount == 1)
        #expect(try fixture.installedVersion() == "1.4.0")

        var installedVersion: String?
        updater.onDidInstallUpdate = { update in
            #expect(update.applicationURL == fixture.installedApplicationURL)
            #expect(update.codeHash.count == 20)
            installedVersion = try? ReleaseFixture.version(of: update.applicationURL)
        }
        try updater.installPreparedUpdate()
        #expect(installedVersion == "1.5.0")
        #expect(updater.phase == .installed)
        #expect(try fixture.installedVersion() == "1.5.0")
    }

    @Test func updatesThatDoNotMatchTheReleaseAreRejected() async throws {
        let cases: [(String, applicationVersion: String, bundleIdentifier: String, signature: ReleaseFixture.CodeSignature, digest: String?, UpdateError)] = [
            ("digest", "1.5.0", ReleaseFixture.bundleIdentifier, .valid, "sha256:00", .damagedArchive),
            ("version", "1.6.0", ReleaseFixture.bundleIdentifier, .valid, nil, .unexpectedApplication),
            ("bundle", "1.5.0", "com.example.Other", .valid, nil, .unexpectedApplication),
            ("unsigned", "1.5.0", ReleaseFixture.bundleIdentifier, .missing, nil, .invalidSignature),
            ("tampered", "1.5.0", ReleaseFixture.bundleIdentifier, .broken, nil, .invalidSignature)
        ]
        for (name, applicationVersion, bundleIdentifier, signature, digest, error) in cases {
            let fixture = try ReleaseFixture()
            defer { fixture.cleanUp() }
            try fixture.publish(
                version: "1.5.0",
                applicationVersion: applicationVersion,
                bundleIdentifier: bundleIdentifier,
                codeSignature: signature,
                digest: digest
            )
            let updater = fixture.makeUpdater(named: #function + name)

            await updater.checkForUpdates()
            await updater.prepareUpdate()
            #expect(updater.phase == .failed(error.localizedDescription), "\(name)")
            #expect(!updater.canInstallUpdate, "\(name)")
            #expect(try fixture.installedVersion() == "1.4.0", "\(name)")
        }
    }

    @Test(arguments: ReleaseFixture.ReleaseSignature.allCases.filter { $0 != .valid }, [false, true])
    func releasesWithoutAValidSignatureAreNeverInstalled(
        signature: ReleaseFixture.ReleaseSignature,
        automatically: Bool
    ) async throws {
        let fixture = try ReleaseFixture()
        defer { fixture.cleanUp() }
        try fixture.publish(version: "1.5.0", releaseSignature: signature)
        let updater = fixture.makeUpdater(named: "\(#function).\(signature).\(automatically)")
        var preparedCount = 0
        updater.onUpdatePrepared = { preparedCount += 1 }
        updater.automaticallyInstallsUpdates = automatically

        await updater.checkForUpdates()
        if !automatically {
            #expect(updater.phase == .idle)
            await updater.prepareUpdate()
        }

        switch signature {
        case .missing:
            #expect(updater.phase == .failed(UpdateError.missingReleaseSignature.localizedDescription))
        case .notUploaded:
            guard case .failed = updater.phase else {
                Issue.record("Unexpected phase \(updater.phase)")
                break
            }
        default:
            #expect(updater.phase == .failed(UpdateError.invalidReleaseSignature.localizedDescription))
        }
        #expect(preparedCount == 0)
        try updater.installPreparedUpdate()
        #expect(try fixture.installedVersion() == "1.4.0")
        #expect(!updater.canInstallUpdate)
        #expect(updater.release?.pageURL == URL(string: "https://github.com/dhkey/Beacon/releases/tag/v1.5.0"))
    }
}
