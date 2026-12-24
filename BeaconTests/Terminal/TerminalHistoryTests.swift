import Foundation
import Testing
@testable import Beacon

@MainActor
struct TerminalHistoryTests {
    @Test func arrowsGoThroughCommandsAndBackToTheTypedOne() {
        let history = TerminalHistory(defaults: isolatedDefaults(named: #function))
        #expect(history.move(by: -1, from: "") == nil)
        history.record("one")
        history.record("two")

        #expect(history.move(by: 1, from: "typed") == nil)
        #expect(history.move(by: -1, from: "typed") == "two")
        #expect(history.move(by: -1, from: "two") == "one")
        #expect(history.move(by: -1, from: "one") == nil)
        #expect(history.move(by: 1, from: "one") == "two")
        #expect(history.move(by: 1, from: "two") == "typed")
    }

    @Test func commandsAreSavedWithoutRepeatsOrOnesThatStartWithASpace() {
        let defaults = isolatedDefaults(named: #function)
        let history = TerminalHistory(defaults: defaults)
        for command in ["ls", "ls", " export TOKEN=secret", "pwd", "ls"] {
            history.record(command)
        }
        #expect(TerminalHistory(defaults: defaults).commands == ["ls", "pwd", "ls"])

        for number in 0..<TerminalHistory.maximumCount {
            history.record("echo \(number)")
        }
        #expect(history.commands.count == TerminalHistory.maximumCount)
        #expect(history.commands.first == "echo 0")

        history.clear()
        #expect(TerminalHistory(defaults: defaults).commands.isEmpty)
    }
}
