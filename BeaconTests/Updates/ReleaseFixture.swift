import CryptoKit
import Foundation
import Testing
@testable import Beacon

struct ReleaseFixture {
    enum CodeSignature {
        case valid
        case missing
        case broken
    }

    enum ReleaseSignature: CaseIterable {
        case valid
        case missing
        case notUploaded
        case empty
        case malformed
        case wrongKey
        case tamperedArchive
    }

    static let bundleIdentifier = "com.dhkey.Beacon"
    /// A throwaway key; tests never use the real ones.
    static let signingKey = Curve25519.Signing.PrivateKey()

    let directory: URL
    let installedApplicationURL: URL

    private var feedURL: URL {
        directory.appending(path: "latest.json")
    }

    init() throws {
        directory = try temporaryDirectory()
        installedApplicationURL = try Self.makeApplication(
            version: "1.4.0",
            in: directory.appending(path: "Installed")
        )
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: directory)
    }

    @MainActor
    func makeUpdater(
        currentVersion: String = "1.4.0",
        feedURL: URL? = nil,
        named name: String = #function,
        file: String = #fileID
    ) -> Updater {
        Updater(
            defaults: isolatedDefaults(named: name, file: file),
            currentVersion: currentVersion,
            applicationURL: installedApplicationURL,
            bundleIdentifier: Self.bundleIdentifier,
            latestReleaseURL: feedURL ?? self.feedURL,
            downloadsURL: directory,
            signingPublicKeys: [Self.publicKey(of: Self.signingKey)]
        )
    }

    func installedVersion() throws -> String? {
        try Self.version(of: installedApplicationURL)
    }

    func writeFeed(tag: String, assets: [(name: String, digest: String?)]) throws {
        try Self.feed(tag: tag, assets: assets).write(to: feedURL)
    }

    func publish(
        version: String,
        applicationVersion: String? = nil,
        bundleIdentifier: String = Self.bundleIdentifier,
        codeSignature: CodeSignature = .valid,
        digest: String? = nil,
        releaseSignature: ReleaseSignature = .valid
    ) throws {
        let releaseURL = directory.appending(path: "v\(version)", directoryHint: .isDirectory)
        let applicationURL = try Self.makeApplication(
            version: applicationVersion ?? version,
            bundleIdentifier: bundleIdentifier,
            codeSignature: codeSignature,
            in: releaseURL
        )
        let archiveURL = releaseURL.appending(path: "Beacon-v\(version).zip")
        try Self.run("/usr/bin/ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", applicationURL.path, archiveURL.path)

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
        let archiveDigest = try Self.run("/usr/bin/shasum", "-a", "256", archiveURL.path).prefix(64)
        var assets: [(name: String, digest: String?)] = [
            (archiveURL.lastPathComponent, digest ?? "sha256:\(archiveDigest)")
        ]
        if releaseSignature != .missing {
            assets.append((signatureURL.lastPathComponent, nil))
        }
        try writeFeed(tag: "v\(version)", assets: assets)
    }

    static func publicKey(of key: Curve25519.Signing.PrivateKey) -> String {
        key.publicKey.rawRepresentation.base64EncodedString()
    }

    static func version(of applicationURL: URL) throws -> String? {
        let data = try Data(contentsOf: applicationURL.appending(path: "Contents/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return info?["CFBundleShortVersionString"] as? String
    }

    static func feed(tag: String, assets: [(name: String, digest: String?)]) throws -> Data {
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

    private static func makeApplication(
        version: String,
        bundleIdentifier: String = Self.bundleIdentifier,
        codeSignature: CodeSignature = .missing,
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

        if codeSignature != .missing {
            try run("/usr/bin/codesign", "--force", "--sign", "-", applicationURL.path)
        }
        if codeSignature == .broken {
            try "#!/bin/sh\nexit 1\n".write(to: executableURL, atomically: false, encoding: .utf8)
        }
        return applicationURL
    }

    @discardableResult
    private static func run(_ executablePath: String, _ arguments: String...) throws -> String {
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
