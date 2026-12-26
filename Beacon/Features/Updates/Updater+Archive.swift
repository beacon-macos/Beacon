import CryptoKit
import Foundation
import Security

extension Updater {
    nonisolated struct VerifiedUpdate {
        let applicationURL: URL
        let codeHash: Data
    }

    /// Verifies the archive in memory, then extracts it into a temporary folder on the application's volume so the
    /// result can be swapped into place.
    nonisolated static func unpack(
        _ data: Data,
        archive: Release.Archive,
        signature: Data,
        publicKeys: [String],
        version: String,
        bundleIdentifier: String?,
        replacing applicationURL: URL
    ) throws -> VerifiedUpdate {
        let digest = SHA256.hash(data: data).hexadecimalText
        guard digest == archive.sha256 else { throw UpdateError.damagedArchive }
        try verify(data, signature: signature, publicKeys: publicKeys)

        let fileManager = FileManager.default
        let directory = try fileManager.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: applicationURL,
            create: true
        )
        do {
            let newApplicationURL = try extractApplication(from: data, into: directory)
            try checkIdentity(of: newApplicationURL, bundleIdentifier: bundleIdentifier, version: version)
            return VerifiedUpdate(applicationURL: newApplicationURL, codeHash: try verifiedCodeHash(of: newApplicationURL))
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }

    private nonisolated static func extractApplication(from data: Data, into directory: URL) throws -> URL {
        let fileManager = FileManager.default
        let archiveURL = directory.appending(path: "Update.zip")
        try data.write(to: archiveURL)

        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", archiveURL.path, directory.path]
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw UpdateError.damagedArchive }
        try fileManager.removeItem(at: archiveURL)

        let applications = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "app" }
        guard applications.count == 1, let applicationURL = applications.first else {
            throw UpdateError.missingApplication
        }
        return applicationURL
    }

    private nonisolated static func checkIdentity(
        of applicationURL: URL,
        bundleIdentifier: String?,
        version: String
    ) throws {
        guard let bundle = Bundle(url: applicationURL) else { throw UpdateError.missingApplication }
        guard bundle.bundleIdentifier == bundleIdentifier,
              bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
            throw UpdateError.unexpectedApplication
        }
    }

    private nonisolated static func verifiedCodeHash(of applicationURL: URL) throws -> Data {
        var staticCode: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(applicationURL as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode,
              SecStaticCodeCheckValidity(staticCode, flags, nil) == errSecSuccess else {
            throw UpdateError.invalidSignature
        }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, [], &information) == errSecSuccess,
              let codeHash = (information as? [CFString: Any])?[kSecCodeInfoUnique] as? Data else {
            throw UpdateError.invalidSignature
        }
        return codeHash
    }
}
