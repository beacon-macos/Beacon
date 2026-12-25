import CryptoKit
import Foundation
import Security

extension Updater {
    nonisolated struct VerifiedUpdate {
        let applicationURL: URL
        /// Identifies the code that was verified.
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
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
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
            guard applications.count == 1, let newApplicationURL = applications.first,
                  let bundle = Bundle(url: newApplicationURL) else { throw UpdateError.missingApplication }
            guard bundle.bundleIdentifier == bundleIdentifier,
                  bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
                throw UpdateError.unexpectedApplication
            }

            var staticCode: SecStaticCode?
            let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
            guard SecStaticCodeCreateWithPath(newApplicationURL as CFURL, [], &staticCode) == errSecSuccess,
                  let staticCode,
                  SecStaticCodeCheckValidity(staticCode, flags, nil) == errSecSuccess else {
                throw UpdateError.invalidSignature
            }
            var information: CFDictionary?
            guard SecCodeCopySigningInformation(staticCode, [], &information) == errSecSuccess,
                  let codeHash = (information as? [CFString: Any])?[kSecCodeInfoUnique] as? Data else {
                throw UpdateError.invalidSignature
            }
            return VerifiedUpdate(applicationURL: newApplicationURL, codeHash: codeHash)
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }
}
