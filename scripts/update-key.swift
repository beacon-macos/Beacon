#!/usr/bin/swift -suppress-warnings
// Manages the Ed25519 key that signs Beacon updates. The private key is kept only in the login keychain, as Base64,
// and this script never prints it.
//
//   scripts/update-key.swift generate [name]     Creates a key and prints its public key.
//   scripts/update-key.swift sign <file> [name]  Writes <file>.sig and prints the public key that verifies it.

import CryptoKit
import Foundation
import Security

let service = "Beacon Update Signing Key"
let defaultName = "primary"

struct Failure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }

    init(_ action: String, _ status: OSStatus) {
        let reason = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
        description = "Could not \(action): \(reason) (\(status))"
    }
}

func generate(name: String) throws -> String {
    // Without trusted applications, macOS asks for permission every time the key is read.
    var access: SecAccess?
    var status = SecAccessCreate("\(service) (\(name))" as CFString, [] as CFArray, &access)
    guard status == errSecSuccess, let access else { throw Failure("protect the key", status) }

    let key = Curve25519.Signing.PrivateKey()
    status = SecItemAdd([
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: service,
        kSecAttrLabel: service,
        kSecAttrAccount: name,
        kSecAttrAccess: access,
        kSecValueData: key.rawRepresentation.base64EncodedData()
    ] as CFDictionary, nil)
    if status == errSecDuplicateItem {
        throw Failure("The keychain already has a key named \"\(name)\". Choose another name; existing keys are never replaced.")
    }
    guard status == errSecSuccess else { throw Failure("save the key", status) }
    return key.publicKey.rawRepresentation.base64EncodedString()
}

func sign(_ fileURL: URL, name: String) throws -> String {
    let file = try Data(contentsOf: fileURL)

    var item: CFTypeRef?
    let status = SecItemCopyMatching([
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: service,
        kSecAttrAccount: name,
        kSecReturnData: true
    ] as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else {
        throw Failure("read the key named \"\(name)\"", status)
    }
    let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let rawKey = Data(base64Encoded: text),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: rawKey) else {
        throw Failure("The keychain item named \"\(name)\" does not contain a signing key.")
    }

    let signature = try key.signature(for: file).base64EncodedString()
    try Data("\(signature)\n".utf8).write(to: fileURL.appendingPathExtension("sig"))
    return key.publicKey.rawRepresentation.base64EncodedString()
}

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    switch (arguments.first, arguments.count) {
    case ("generate", 1...2):
        print(try generate(name: arguments.count == 2 ? arguments[1] : defaultName))
    case ("sign", 2...3):
        print(try sign(URL(filePath: arguments[1]), name: arguments.count == 3 ? arguments[2] : defaultName))
    default:
        throw Failure("Usage: update-key.swift generate [name] | sign <file> [name]")
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
