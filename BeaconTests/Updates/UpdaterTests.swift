import CryptoKit
import Foundation
import Testing
@testable import Beacon

struct UpdaterTests {

    private static let bundleIdentifier = "com.dhkey.Beacon"

    /// A throwaway key; tests never use the real ones.
    private static let signingKey = Curve25519.Signing.PrivateKey()
    private static let signingPublicKeys = [publicKey(of: signingKey)]

    private enum Signature {
        case valid
        case missing
        case broken
    }

    private enum ReleaseSignature: CaseIterable {
        case valid
        case missing
        case notUploaded
        case empty
        case malformed
        case wrongKey
        case tamperedArchive
    }

    @Test func releaseUsesTheTaggedArchiveItsDigestAndSignature() throws {
        let release = try Updater.release(from: feed(tag: "v1.5.0", assets: [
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

        let unsigned = try Updater.release(from: feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.zip", "sha256:00"),
            ("Beacon-v1.5.0.dmg.sig", "sha256:01")
        ]))
        #expect(unsigned.archive != nil)
        #expect(unsigned.archive?.signatureURL == nil)

        let withoutDigest = try Updater.release(from: feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.zip", nil)
        ]))
        #expect(withoutDigest.archive == nil)
        #expect(try Updater.release(from: feed(tag: "v1.5.0", assets: [])).archive == nil)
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
        let signature = try Self.signingKey.signature(for: archive).base64EncodedData()
        let publicKey = Self.publicKey(of: Self.signingKey)
        let otherPublicKey = Self.publicKey(of: Curve25519.Signing.PrivateKey())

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

    @Test @MainActor func checkOffersOnlyNewerReleases() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let feedURL = directory.appending(path: "latest.json")
        try feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.zip", "sha256:00")
        ]).write(to: feedURL)

        let updater = updater(currentVersion: "1.4.0", feedURL: feedURL, in: directory, named: #function)
        await updater.checkForUpdates()
        #expect(updater.release?.version == "1.5.0")
        #expect(updater.phase == .idle)
        #expect(updater.lastCheckDate != nil)
        #expect(updater.checkErrorMessage == nil)

        let current = self.updater(currentVersion: "1.5.0", feedURL: feedURL, in: directory, named: #function + ".current")
        await current.checkForUpdates()
        #expect(current.release == nil)

        let offline = self.updater(
            currentVersion: "1.4.0",
            feedURL: directory.appending(path: "missing.json"),
            in: directory,
            named: #function + ".offline"
        )
        await offline.checkForUpdates()
        #expect(offline.release == nil)
        #expect(offline.checkErrorMessage != nil)
    }

    @Test @MainActor func launcherShowsTheUpdateAfterTheFavorites() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let feedURL = directory.appending(path: "latest.json")
        try feed(tag: "v1.5.0", assets: [
            ("Beacon-v1.5.0.zip", "sha256:00")
        ]).write(to: feedURL)
        let defaults = isolatedDefaults(named: #function)
        defaults.set([LauncherResultID.settings, "command:applications"], forKey: "launcherFavoriteIDs")
        let updater = updater(currentVersion: "1.4.0", feedURL: feedURL, in: directory, named: #function + ".updater")
        let model = LauncherModel(defaults: defaults, updater: updater)

        #expect(model.results.map(\.id) == [LauncherResultID.settings, "command:applications"])

        model.query = "check for updates"
        #expect(model.results.first?.id == LauncherResultID.update)
        #expect(model.results.first?.target == .checkForUpdates)
        #expect(!model.chooseOption(.toggleFavorite))

        model.runSelected()
        try await waitUntil { updater.release != nil }

        model.query = ""
        #expect(model.results.map(\.id) == [
            LauncherResultID.settings,
            "command:applications",
            LauncherResultID.update
        ])
        #expect(model.results.last?.title == "Beacon 1.5.0 is available")
        #expect(model.results.last?.subtitle == "Press Return to update and relaunch Beacon")
        #expect(model.results.last?.target == .update)
        model.selectResult(at: 2)
        #expect(!model.chooseOption(.toggleFavorite))
    }

    @Test @MainActor func updateIsAnnouncedUntilItIsSeen() {
        let defaults = isolatedDefaults(named: #function)
        #expect(!Updater(defaults: defaults, currentVersion: "1.9.0").hasUnseenUpdate)
        #expect(!Updater(defaults: defaults, currentVersion: "1.9.0").hasUnseenUpdate)

        #expect(Updater(defaults: defaults, currentVersion: "1.10.0").hasUnseenUpdate)
        let updated = Updater(defaults: defaults, currentVersion: "1.10.0")
        #expect(updated.hasUnseenUpdate)
        updated.markUpdateAsSeen()
        #expect(!updated.hasUnseenUpdate)
        #expect(!Updater(defaults: defaults, currentVersion: "1.10.0").hasUnseenUpdate)

        #expect(!Updater(defaults: defaults, currentVersion: "1.9.0").hasUnseenUpdate)
        #expect(!Updater(defaults: defaults, currentVersion: "1.10.0").hasUnseenUpdate)
    }

    @Test @MainActor func updateFromAVersionWithoutTheNoticeIsAnnounced() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set(Date.now, forKey: "lastUpdateCheckDate")
        let updater = Updater(defaults: defaults, currentVersion: "1.15.0")
        #expect(updater.hasUnseenUpdate)
        updater.markUpdateAsSeen()
        #expect(!Updater(defaults: defaults, currentVersion: "1.15.0").hasUnseenUpdate)
    }

    @Test @MainActor func updateNoticeOnTheHomePageOpensTheChangelog() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set("1.4.0", forKey: "lastSeenVersion")
        let updater = Updater(defaults: defaults, currentVersion: "1.5.0")
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: defaults, updater: updater, workspace: workspace)
        var dismissCount = 0
        model.onDismiss = { dismissCount += 1 }
        #expect(model.isShowingUpdateNotice)

        model.openClipboardHistory()
        #expect(!model.isShowingUpdateNotice)
        model.goBack()
        #expect(model.isShowingUpdateNotice)

        model.openChangelog()
        #expect(workspace.openedURLs == [
            URL(string: "https://github.com/dhkey/Beacon/blob/v1.5.0/CHANGELOG.md")!
        ])
        #expect(dismissCount == 1)

        updater.markUpdateAsSeen()
        #expect(!model.isShowingUpdateNotice)
    }

    @Test @MainActor func automaticUpdateIsPreparedAndReplacesTheApplication() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let applicationURL = try makeApplication(version: "1.4.0", in: directory.appending(path: "Installed"))
        let feedURL = try publish(version: "1.5.0", in: directory)
        let updater = Updater(
            defaults: isolatedDefaults(named: #function),
            currentVersion: "1.4.0",
            applicationURL: applicationURL,
            bundleIdentifier: Self.bundleIdentifier,
            latestReleaseURL: feedURL,
            downloadsURL: directory,
            signingPublicKeys: Self.signingPublicKeys
        )
        var preparedCount = 0
        updater.onUpdatePrepared = { preparedCount += 1 }
        updater.automaticallyInstallsUpdates = true

        await updater.checkForUpdates()
        #expect(updater.phase == .ready)
        #expect(preparedCount == 1)
        #expect(try version(of: applicationURL) == "1.4.0")

        var installedVersion: String?
        updater.onDidInstallUpdate = { update in
            #expect(update.applicationURL == applicationURL)
            #expect(update.codeHash.count == 20)
            installedVersion = try? version(of: update.applicationURL)
        }
        try updater.installPreparedUpdate()
        #expect(installedVersion == "1.5.0")
        #expect(updater.phase == .installed)
        #expect(try version(of: applicationURL) == "1.5.0")
    }

    @Test @MainActor func updatesThatDoNotMatchTheReleaseAreRejected() async throws {
        let cases: [(String, applicationVersion: String, bundleIdentifier: String, signature: Signature, digest: String?, UpdateError)] = [
            ("digest", "1.5.0", Self.bundleIdentifier, .valid, "sha256:00", .damagedArchive),
            ("version", "1.6.0", Self.bundleIdentifier, .valid, nil, .unexpectedApplication),
            ("bundle", "1.5.0", "com.example.Other", .valid, nil, .unexpectedApplication),
            ("unsigned", "1.5.0", Self.bundleIdentifier, .missing, nil, .invalidSignature),
            ("tampered", "1.5.0", Self.bundleIdentifier, .broken, nil, .invalidSignature)
        ]
        for (name, applicationVersion, bundleIdentifier, signature, digest, error) in cases {
            let directory = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let applicationURL = try makeApplication(version: "1.4.0", in: directory.appending(path: "Installed"))
            let feedURL = try publish(
                version: "1.5.0",
                applicationVersion: applicationVersion,
                bundleIdentifier: bundleIdentifier,
                signature: signature,
                digest: digest,
                in: directory
            )
            let updater = Updater(
                defaults: isolatedDefaults(named: #function + name),
                currentVersion: "1.4.0",
                applicationURL: applicationURL,
                bundleIdentifier: Self.bundleIdentifier,
                latestReleaseURL: feedURL,
                downloadsURL: directory,
                signingPublicKeys: Self.signingPublicKeys
            )

            await updater.checkForUpdates()
            await updater.prepareUpdate()
            #expect(updater.phase == .failed(error.localizedDescription), "\(name)")
            #expect(!updater.canInstallUpdate, "\(name)")
            #expect(try version(of: applicationURL) == "1.4.0", "\(name)")
        }
    }

    @Test(arguments: ReleaseSignature.allCases.filter { $0 != .valid }, [false, true])
    @MainActor
    private func releasesWithoutAValidSignatureAreNeverInstalled(
        signature: ReleaseSignature,
        automatically: Bool
    ) async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let applicationURL = try makeApplication(version: "1.4.0", in: directory.appending(path: "Installed"))
        let updater = Updater(
            defaults: isolatedDefaults(named: "\(#function).\(signature).\(automatically)"),
            currentVersion: "1.4.0",
            applicationURL: applicationURL,
            bundleIdentifier: Self.bundleIdentifier,
            latestReleaseURL: try publish(version: "1.5.0", releaseSignature: signature, in: directory),
            downloadsURL: directory,
            signingPublicKeys: Self.signingPublicKeys
        )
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
        #expect(try version(of: applicationURL) == "1.4.0")
        #expect(!updater.canInstallUpdate)
        #expect(updater.release?.pageURL == URL(string: "https://github.com/dhkey/Beacon/releases/tag/v1.5.0"))
    }

    @MainActor
    private func updater(currentVersion: String, feedURL: URL, in directory: URL, named name: String) -> Updater {
        let applicationURL = directory.appending(path: "Beacon.app", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: applicationURL, withIntermediateDirectories: true)
        return Updater(
            defaults: isolatedDefaults(named: name),
            currentVersion: currentVersion,
            applicationURL: applicationURL,
            bundleIdentifier: Self.bundleIdentifier,
            latestReleaseURL: feedURL
        )
    }

    private func publish(
        version: String,
        applicationVersion: String? = nil,
        bundleIdentifier: String = Self.bundleIdentifier,
        signature: Signature = .valid,
        digest: String? = nil,
        releaseSignature: ReleaseSignature = .valid,
        in directory: URL
    ) throws -> URL {
        let releaseURL = directory.appending(path: "v\(version)", directoryHint: .isDirectory)
        let applicationURL = try makeApplication(
            version: applicationVersion ?? version,
            bundleIdentifier: bundleIdentifier,
            signature: signature,
            in: releaseURL
        )
        let archiveURL = releaseURL.appending(path: "Beacon-v\(version).zip")
        try run("/usr/bin/ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", applicationURL.path, archiveURL.path)

        let signingKey = releaseSignature == .wrongKey ? Curve25519.Signing.PrivateKey() : Self.signingKey
        let signatureData = switch releaseSignature {
        case .empty: Data()
        case .malformed: Data("not a signature".utf8)
        default: try signingKey.signature(for: Data(contentsOf: archiveURL)).base64EncodedData()
        }
        let signatureURL = archiveURL.appendingPathExtension("sig")
        if releaseSignature != .notUploaded {
            try signatureData.write(to: signatureURL)
        }
        if releaseSignature == .tamperedArchive {
            // Unpacking this would report a damaged archive, so the signature has to be checked first.
            try Data("not the signed archive".utf8).write(to: archiveURL)
        }

        // Whoever can replace the archive on GitHub also gets a matching digest.
        let archiveDigest = try run("/usr/bin/shasum", "-a", "256", archiveURL.path).prefix(64)
        var assets: [(name: String, digest: String?)] = [
            (archiveURL.lastPathComponent, digest ?? "sha256:\(archiveDigest)")
        ]
        if releaseSignature != .missing {
            assets.append((signatureURL.lastPathComponent, nil))
        }
        let feedURL = directory.appending(path: "latest.json")
        try feed(tag: "v\(version)", assets: assets).write(to: feedURL)
        return feedURL
    }

    private static func publicKey(of key: Curve25519.Signing.PrivateKey) -> String {
        key.publicKey.rawRepresentation.base64EncodedString()
    }

    private func makeApplication(
        version: String,
        bundleIdentifier: String = Self.bundleIdentifier,
        signature: Signature = .missing,
        in directory: URL
    ) throws -> URL {
        let applicationURL = directory.appending(path: "Beacon.app", directoryHint: .isDirectory)
        let executableURL = applicationURL.appending(path: "Contents/MacOS/Beacon")
        try FileManager.default.createDirectory(
            at: executableURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "#!/bin/sh\n".write(to: executableURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executableURL.path)
        let info = [
            "CFBundleExecutable": "Beacon",
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: applicationURL.appending(path: "Contents/Info.plist"))

        if signature != .missing {
            try run("/usr/bin/codesign", "--force", "--sign", "-", applicationURL.path)
        }
        if signature == .broken {
            try "#!/bin/sh\nexit 1\n".write(to: executableURL, atomically: false, encoding: .utf8)
        }
        return applicationURL
    }

    private func version(of applicationURL: URL) throws -> String? {
        let data = try Data(contentsOf: applicationURL.appending(path: "Contents/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return info?["CFBundleShortVersionString"] as? String
    }

    private func feed(tag: String, assets: [(name: String, digest: String?)]) throws -> Data {
        let feed: [String: Any] = [
            "tag_name": tag,
            "html_url": "https://github.com/dhkey/Beacon/releases/tag/\(tag)",
            "assets": assets.map { asset in
                var object = ["name": asset.name, "browser_download_url": "https://example.com/\(asset.name)"]
                object["digest"] = asset.digest
                return object
            }
        ]
        return try JSONSerialization.data(withJSONObject: feed)
    }

    @discardableResult
    private func run(_ executablePath: String, _ arguments: String...) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(filePath: executablePath)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "\(executablePath) \(arguments.joined(separator: " "))")
        return String(decoding: data, as: UTF8.self)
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
