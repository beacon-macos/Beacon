import Foundation
@testable import Beacon

nonisolated extension TerminalScreen {
    mutating func write(_ text: String) {
        append(Data(text.utf8))
    }
}
