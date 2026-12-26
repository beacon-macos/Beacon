import Foundation

nonisolated extension Sequence<UInt8> {
    var hexadecimalText: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
