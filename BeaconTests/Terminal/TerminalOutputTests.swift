import Foundation
import Testing
@testable import Beacon

struct TerminalOutputTests {
    private func text(of chunks: String...) -> String {
        var output = TerminalOutput()
        for chunk in chunks {
            output.append(Data(chunk.utf8))
        }
        return output.text
    }

    @Test func escapeSequencesAreDropped() {
        #expect(text(of: "\u{1B}[1;32mgreen\u{1B}[0m plain") == "green plain")
        #expect(text(of: "\u{1B}]0;title\u{7}after") == "after")
        #expect(text(of: "\u{1B}]8;;https://example.com\u{1B}\\link\u{1B}]8;;\u{1B}\\") == "link")
        #expect(text(of: "\u{1B}(Btext") == "text")
        #expect(text(of: "split \u{1B}[3", "1mred") == "split red")
    }

    @Test func carriageReturnRewritesTheLine() {
        #expect(text(of: "10%\r50%\r100%\ndone\n") == "100%\ndone\n")
        #expect(text(of: "windows\r\nlines\r\n") == "windows\nlines\n")
        #expect(text(of: "last\r") == "last")
        #expect(text(of: "text\n:\r\u{1B}[Kmore") == "text\nmore")
    }

    @Test func redrawnPromptsStayASingleLine() {
        // What Python and zsh send while a command is typed and corrected.
        #expect(text(of: ">>> \r>>> p\r>>> pr\u{1B}[1G>>> print()") == ">>> print()")
        #expect(text(of: ">>> ab+1\u{8}\u{1B}[K\r\n") == ">>> ab+\n")
        #expect(text(of: "% e\u{8}ec\u{8}\u{8}e \u{8}\u{8}echo hi\r\r\nhi") == "% echo hi\nhi")
        #expect(text(of: "abcd\u{1B}[3D\u{1B}[P\u{1B}[@x") == "axcd")
        #expect(text(of: "a\u{1B}[3Cb\u{1B}[5Gc") == "a   c")
    }

    @Test func screensOfOtherProgramsAreLeftOut() {
        #expect(text(of: "before\n\u{1B}[?1049h\u{1B}[2J~\r\n~\u{1B}[?10", "49lafter") == "before\nafter")
    }

    @Test func backspacesAndTabsAreApplied() {
        #expect(text(of: "N\u{8}NA\u{8}AM\u{8}ME\u{8}E") == "NAME")
        #expect(text(of: "é\u{8}e") == "e")
        #expect(text(of: "e\u{301}!") == "é!")
        #expect(text(of: "a\tb\nдва\tb") == "a       b\nдва     b")
    }

    @Test func charactersSplitBetweenChunksAreJoined() {
        var output = TerminalOutput()
        for byte in "привіт 🔦".utf8 {
            output.append(Data([byte]))
        }
        #expect(output.text == "привіт 🔦")
    }

    @Test func longOutputKeepsItsEndInWholeLines() {
        var output = TerminalOutput()
        for number in 1...30_000 {
            output.append(Data("line \(number)\n".utf8))
        }
        #expect(output.isTruncated)
        #expect(output.text.utf8.count <= TerminalOutput.maximumLength)
        #expect(output.text.hasPrefix("line "))
        #expect(output.text.hasSuffix("line 30000\n"))

        var singleLine = TerminalOutput()
        singleLine.append(Data(repeating: UInt8(ascii: "a"), count: TerminalOutput.maximumLength + 10))
        #expect(singleLine.isTruncated)
        #expect(singleLine.text.count == TerminalOutput.maximumLength)
    }
}
