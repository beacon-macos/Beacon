import Foundation
import Testing
@testable import Beacon

struct TerminalScreenTests {
    private func screen(_ text: String, columns: Int = 10, rows: Int = 4) -> TerminalScreen {
        var screen = TerminalScreen(size: TerminalSize(columns: columns, rows: rows))
        screen.append(Data(text.utf8))
        return screen
    }

    @Test func textWrapsAndScrolls() {
        #expect(screen("one\r\ntwo").lines == ["one", "two", "", ""])
        #expect(screen("0123456789ab").lines == ["0123456789", "ab", "", ""])
        // A line that just fits does not leave an empty one behind.
        #expect(screen("0123456789\r\nab").lines == ["0123456789", "ab", "", ""])
        #expect(screen("1\r\n2\r\n3\r\n4\r\n5").lines == ["2", "3", "4", "5"])
        #expect(screen("\u{1B}[?7l0123456789ab").lines.first == "012345678b")
    }

    @Test func linesThatScrollOffAreKept() {
        var scrolled = screen("1\r\n2  \r\n3\r\n4\r\n5\r\n6")
        #expect(scrolled.firstRowNumber == 2)
        #expect(scrolled.firstLineNumber == 0)
        #expect(scrolled.text(from: .init(), to: .init(row: 3, column: 10)) == "1\n2\n3\n4")

        // A program with a screen of its own neither shows nor changes them.
        scrolled.append(Data("\u{1B}[?1049h\u{1B}[4;1H\n\n\n".utf8))
        #expect(scrolled.firstLineNumber == 2)
        scrolled.append(Data("\u{1B}[?1049l".utf8))
        #expect(scrolled.scrollback.count == 2)

        // Lines that a program deletes or scrolls inside a part of the screen are not older output.
        scrolled.append(Data("\u{1B}[H\u{1B}[M\u{1B}[2;3r\u{1B}[3;1H\n\u{1B}[r".utf8))
        #expect(scrolled.scrollback.count == 2)
        // This is what `clear` sends.
        scrolled.append(Data("\u{1B}[H\u{1B}[2J\u{1B}[3J".utf8))
        #expect(scrolled.scrollback.isEmpty)
        #expect(scrolled.firstLineNumber == 2)
    }

    @Test func brokenLinesAreJoinedInCopiedText() {
        let all = (TerminalScreen.Position(), TerminalScreen.Position(row: 3, column: 10))
        #expect(screen("0123456789abc\r\nd").text(from: all.0, to: all.1) == "0123456789abc\nd\n")
        #expect(screen("0123456789\r\nabc").text(from: all.0, to: all.1) == "0123456789\nabc\n\n")
        // Lines that are gone have no text.
        var cleared = screen("1\r\n2\r\n3\r\n4\r\n5\r\n6")
        cleared.append(Data("\u{1B}[3J".utf8))
        #expect(cleared.text(from: .init(), to: .init(row: 1, column: 10)) == "")
        #expect(screen("a漢b").text(from: .init(row: 0, column: 1), to: .init(row: 0, column: 3)) == "漢")
    }

    @Test func cursorMovesAndStaysOnTheScreen() {
        #expect(screen("\u{1B}[2;3Hx").lines == ["", "  x", "", ""])
        #expect(screen("\u{1B}[99;99H").cursor == .init(row: 3, column: 9))
        #expect(screen("abc\u{1B}[2D\u{1B}[Bx\u{1B}[9A\u{1B}[Gy").lines == ["ybc", " x", "", ""])
        #expect(screen("\u{1B}[2;2H\u{1B}7\u{1B}[H\u{1B}8x").lines == ["", " x", "", ""])
    }

    @Test func partsAreErasedInsertedAndDeleted() {
        #expect(screen("abcdef\u{1B}[3G\u{1B}[K").lines.first == "ab")
        #expect(screen("abcdef\u{1B}[3G\u{1B}[1K").lines.first == "   def")
        #expect(screen("abcdef\u{1B}[3G\u{1B}[2P").lines.first == "abef")
        #expect(screen("abcdef\u{1B}[3G\u{1B}[2@").lines.first == "ab  cdef")
        #expect(screen("abcdef\u{1B}[3G\u{1B}[2X").lines.first == "ab  ef")
        #expect(screen("a\r\nb\r\nc\u{1B}[2;1H\u{1B}[J").lines == ["a", "", "", ""])
        #expect(screen("a\r\nb\r\nc\u{1B}[2J").lines == ["", "", "", ""])
    }

    @Test func scrollingRegionKeepsTheOtherLines() {
        let filled = "1\r\n2\r\n3\r\n4"
        #expect(screen(filled + "\u{1B}[2;3r\u{1B}[3;1H\nx").lines == ["1", "3", "x", "4"])
        #expect(screen(filled + "\u{1B}[2;3r\u{1B}[2;1H\u{1B}Mx").lines == ["1", "x", "2", "4"])
        #expect(screen(filled + "\u{1B}[2;1H\u{1B}[L").lines == ["1", "", "2", "3"])
        #expect(screen(filled + "\u{1B}[2;1H\u{1B}[M").lines == ["1", "3", "4", ""])
    }

    @Test func alternateScreenDisappearsWhenItIsLeft() {
        var screen = screen("shell\u{1B}[?1049h\u{1B}[Hvim")
        #expect(screen.isAlternate)
        #expect(screen.lines.first == "vim")
        screen.append(Data("\u{1B}[?1049l$".utf8))
        #expect(!screen.isAlternate)
        #expect(screen.lines.first == "shell$")
    }

    @Test func stylesAreApplied() throws {
        let cells = screen("\u{1B}[1;31ma\u{1B}[38;5;200mb\u{1B}[48;2;1;2;3mc\u{1B}[38:2::4:5:6;7md\u{1B}[me").rows[0]
        #expect(cells[0].style == .init(foreground: .indexed(1), isBold: true))
        #expect(cells[1].style.foreground == .indexed(200))
        #expect(cells[2].style.background == .rgb(0x010203))
        #expect(cells[3].style.foreground == .rgb(0x040506))
        #expect(cells[3].style.isInverse)
        #expect(cells[4].style == .init())
    }

    @Test func wideCombinedAndLineDrawingCharactersTakeTheRightCells() {
        let wide = screen("a漢b")
        #expect(wide.cursor.column == 4)
        #expect(wide.lines.first == "a漢b")
        // Overwriting half of a wide character removes all of it.
        #expect(screen("a漢b\u{1B}[3Gx").lines.first == "a xb")
        #expect(screen("e\u{301}!").lines.first == "é!")
        #expect(screen("\u{1B}(0lqk\u{1B}(Bq").lines.first == "┌─┐q")
        #expect(screen("привіт").cursor.column == 6)
    }

    @Test func questionsAreAnswered() {
        var screen = screen("ab\u{1B}[6n\u{1B}[5n\u{1B}[c")
        #expect(String(decoding: screen.takeReply(), as: UTF8.self) == "\u{1B}[1;3R\u{1B}[0n\u{1B}[?1;2c")
        #expect(screen.takeReply().isEmpty)
    }

    @Test func unknownAndBrokenSequencesAreIgnored() {
        #expect(screen("\u{1B}]0;title\u{7}a\u{1B}Pzz\u{1B}\\b\u{1B}[0%mc\u{1B}[>4;2md").lines.first == "abcd")
        // Whatever a program writes, the screen must survive it.
        var generator = SystemRandomNumberGenerator()
        var random = TerminalScreen(size: TerminalSize(columns: 7, rows: 3))
        let pieces = ["\u{1B}[", "\u{1B}", ";", "9", "2", "?", "漢", "é", "\u{301}", "\n", "\r", "\t", "\u{8}"]
            + "@ABCDEFGHIJKLMPSTXZ`abcdefghlmnrsu78DM()#".map(String.init)
        for _ in 0..<20_000 {
            random.append(Data(pieces.randomElement(using: &generator)!.utf8))
        }
        #expect(random.rows.count == 3)
        #expect(random.rows.allSatisfy { $0.count == 7 })
    }
}
