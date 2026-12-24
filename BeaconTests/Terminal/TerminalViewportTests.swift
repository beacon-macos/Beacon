import Foundation
import Testing
@testable import Beacon

struct TerminalViewportTests {
    /// Nine lines, of which the last two and an empty one are on the screen.
    private var screen = TerminalScreen(size: TerminalSize(columns: 20, rows: 3))
    private var viewport: TerminalViewport

    init() {
        screen.append(Data((1...9).map { "line \($0)\r\n" }.joined().utf8))
        viewport = TerminalViewport(screen: screen)
    }

    private mutating func write(_ text: String) {
        screen.append(Data(text.utf8))
        viewport.update(to: screen)
    }

    private var visibleLines: [String] {
        (0..<3).map { row in String(viewport.cells(inRow: row).map(\.character)).trimmingCharacters(in: .whitespaces) }
    }

    @Test mutating func scrollingStopsAtBothEnds() {
        #expect(viewport.showsNewestLines)
        #expect(visibleLines == ["line 8", "line 9", ""])
        viewport.scroll(by: -2)
        #expect(!viewport.showsNewestLines)
        #expect(visibleLines == ["line 6", "line 7", "line 8"])
        viewport.scroll(by: -100)
        #expect(visibleLines.first == "line 1")
        #expect(viewport.scrollPosition.position == 0)
        viewport.scroll(by: 100)
        #expect(viewport.showsNewestLines)
        #expect(viewport.scrollPosition.position == 1)
    }

    @Test mutating func olderLinesStayInPlaceUntilTheyAreGone() {
        viewport.scroll(by: -4)
        write("line 10\r\nline 11\r\n")
        #expect(visibleLines.first == "line 4")
        write("\u{1B}[3J")
        #expect(viewport.showsNewestLines)

        write("1\r\n2\r\n3\r\n")
        viewport.scroll(by: -1)
        viewport.reset()
        #expect(viewport.showsNewestLines)
    }

    @Test mutating func selectionWorksInBothDirections() {
        #expect(viewport.selectedText == nil)
        viewport.startSelection(at: viewport.position(row: 0, column: 5))
        #expect(viewport.selectedText == nil)
        viewport.extendSelection(to: viewport.position(row: 1, column: 4))
        #expect(viewport.selectedText == "8\nline")
        #expect((0..<3).map { viewport.selectedColumns(inRow: $0) } == [5..<20, 0..<4, nil])
        viewport.extendSelection(to: viewport.position(row: -5, column: -5))
        #expect(viewport.selectedText == "line")

        viewport.selectAll()
        #expect(viewport.selectedText?.hasPrefix("line 1\nline 2\n") == true)
        viewport.reset()
        #expect(viewport.selectedText == nil)
    }

    @Test mutating func wordsAndLinesAreSelected() {
        write("(see /tmp/a-b.txt)")
        viewport.selectWord(at: viewport.position(row: 2, column: 7))
        #expect(viewport.selectedText == "/tmp/a-b.txt")
        viewport.selectWord(at: viewport.position(row: 2, column: 0))
        #expect(viewport.selectedText == nil)
        viewport.selectLine(at: viewport.position(row: 2, column: 7))
        #expect(viewport.selectedText == "(see /tmp/a-b.txt)")
    }

    @Test mutating func selectionStaysWhileItsTextDoes() {
        viewport.selectLine(at: viewport.position(row: 0, column: 0))
        write("new\r\nnew\r\nnew\r\n")
        #expect(viewport.selectedText == "line 8")

        // Text that is cleared cannot be copied, and neither can what takes its place.
        write("\u{1B}[H\u{1B}[2J\u{1B}[3J$ ")
        #expect(viewport.selectedText == nil)

        write("\r\nprogress 1%")
        viewport.selectLine(at: viewport.position(row: 1, column: 0))
        write("\rprogress 2%")
        #expect(viewport.selectedText == nil)

        viewport.selectLine(at: viewport.position(row: 1, column: 0))
        write("\u{1B}[?1049h")
        #expect(viewport.selectedText == nil)
    }
}
