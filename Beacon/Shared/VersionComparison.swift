import Foundation

extension String {
    nonisolated func isNewerVersion(than other: String) -> Bool {
        compare(other, options: .numeric) == .orderedDescending
    }
}
