import Foundation
import Testing
@testable import Beacon

/// Empty preferences that belong to one test.
func isolatedDefaults(named name: String, file: String = #fileID) -> UserDefaults {
    let suiteName = "\(file.replacingOccurrences(of: "/", with: ".")).\(name)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}

func temporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "BeaconTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// Waits up to five seconds for asynchronous work to finish.
@MainActor
func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<500 where !condition() {
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(condition())
}
