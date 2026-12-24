import CryptoKit
import Foundation

extension Updater {
    /// Base64 Ed25519 public keys whose signatures Beacon accepts. While the list is empty, no update installs.
    ///
    /// The private keys stay in the maintainer's keychain and never reach GitHub, so access to the repository or its
    /// workflows is not enough to ship an update. To rotate a key, see "Signing key" in the README.
    nonisolated static let signingPublicKeys: [String] = [
        "OSk5Rqqzcarv9/16NEDJAQnjFrICv7onX9Dvs5pvWxM="
    ]

    /// Checks the contents of a `.sig` file, a Base64 Ed25519 signature, against the exact bytes of the archive.
    nonisolated static func verify(_ archive: Data, signature: Data, publicKeys: [String]) throws {
        let text = String(decoding: signature, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let signature = Data(base64Encoded: text) else { throw UpdateError.invalidReleaseSignature }
        let isTrusted = publicKeys.contains { publicKey in
            guard let data = Data(base64Encoded: publicKey),
                  let key = try? Curve25519.Signing.PublicKey(rawRepresentation: data) else { return false }
            return key.isValidSignature(signature, for: archive)
        }
        guard isTrusted else { throw UpdateError.invalidReleaseSignature }
    }
}
