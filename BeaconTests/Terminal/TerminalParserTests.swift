import Foundation
import Testing
@testable import Beacon

struct TerminalParserTests {
    private func events(_ text: String) -> [TerminalParser.Event] {
        var parser = TerminalParser()
        return text.utf8.compactMap { parser.parse($0) }
    }

    @Test func charactersAndControlsAreSeparated() {
        #expect(events("aї\r漢") == [.character("a"), .character("ї"), .control(0x0D), .character("漢")])
        // A character that is cut off does not take the next one with it.
        var parser = TerminalParser()
        #expect([0xD0, 0x61].compactMap { parser.parse($0) } == [.character("a")])
    }

    @Test func escapesHaveAnIntermediateCharacterAtMost() {
        #expect(events("\u{1B}7\u{1B}(0") == [.escape("7", intermediate: nil), .escape("0", intermediate: "(")])
    }

    @Test func controlSequencesAreTakenApart() {
        #expect(events("\u{1B}[H") == [.controlSequence(.init(final: "H"))])
        #expect(events("\u{1B}[?25;7l") == [.controlSequence(.init(final: "l", prefix: "?", values: [[25], [7]]))])
        #expect(events("\u{1B}[38:2::4;;7m") == [
            .controlSequence(.init(final: "m", values: [[38, 2, 0, 4], [0], [7]]))
        ])
        #expect(events("\u{1B}[2 q") == [.controlSequence(.init(final: "q", intermediates: " ", values: [[2]]))])
        // A control character inside a sequence works at once.
        #expect(events("\u{1B}[1\n0A") == [.control(0x0A), .controlSequence(.init(final: "A", values: [[10]]))])

        let sequence = TerminalParser.ControlSequence(final: "H", values: [[2], [5, 6]])
        #expect((0..<3).map(sequence.value) == [2, 5, 0])
    }

    @Test func stringsAreLeftOut() {
        #expect(events("\u{1B}]0;title\u{7}a") == [.character("a")])
        #expect(events("\u{1B}Pdata\u{1B}\\b") == [.character("b")])
        // Another sequence ends a string that is not finished.
        #expect(events("\u{1B}]0;title\u{1B}[H") == [.controlSequence(.init(final: "H"))])
    }
}
