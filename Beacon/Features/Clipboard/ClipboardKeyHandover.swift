import Foundation
import Security

/// The keychain gives a key only to the version of Beacon that added it, so after an update the new version has to add
/// the key itself. The version that it replaced starts it once for that and sends the key through a pipe.
nonisolated enum ClipboardKeyHandover {
    enum Failure: Error {
        case unexpectedApplication
        case notAdded
    }

    private static let argument = "--add-clipboard-key"
    private static let keyLength = 32
    private static let timeLimit: TimeInterval = 5

    /// Returns the name under which the new version added the key.
    static func send(_ key: Data, to update: Updater.VerifiedUpdate) throws -> String {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = Bundle(url: update.applicationURL)?.executableURL
        process.arguments = [argument]
        process.standardInput = input
        process.standardOutput = output
        // Otherwise writing to a process that has already quit would end Beacon.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeLimit, execute: timeout)
        defer { timeout.cancel() }

        // Another program could have replaced the files since they were verified.
        guard isRunning(process.processIdentifier, codeHash: update.codeHash) else {
            process.terminate()
            throw Failure.unexpectedApplication
        }
        try input.fileHandleForWriting.write(contentsOf: key)
        try input.fileHandleForWriting.close()
        let answer = try output.fileHandleForReading.readToEnd() ?? Data()
        guard let id = UUID(uuidString: String(decoding: answer, as: UTF8.self)) else { throw Failure.notAdded }
        return id.uuidString
    }

    /// Returns `false` when Beacon was not started to receive a key.
    static func receiveIfRequested(keychain: ClipboardKeychain) -> Bool {
        guard CommandLine.arguments.dropFirst().first == argument else { return false }
        let id = UUID().uuidString
        if let key = try? FileHandle.standardInput.readToEnd(), key.count == keyLength,
           (try? keychain.add(key, withID: id)) != nil {
            try? FileHandle.standardOutput.write(contentsOf: Data(id.utf8))
        }
        return true
    }

    private static func isRunning(_ processIdentifier: pid_t, codeHash: Data) -> Bool {
        let attributes = [kSecGuestAttributePid: processIdentifier] as CFDictionary
        let hash = codeHash.map { String(format: "%02x", $0) }.joined()
        var code: SecCode?
        var requirement: SecRequirement?
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString("cdhash H\"\(hash)\"" as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }
}
