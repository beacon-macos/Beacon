import Foundation

extension String {
    /// Compares dotted version strings numerically, so `1.10.0` is newer than `1.9.0`.
    nonisolated func isNewerVersion(than other: String) -> Bool {
        compare(other, options: .numeric) == .orderedDescending
    }
}
