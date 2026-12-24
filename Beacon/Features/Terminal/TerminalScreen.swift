import Foundation

/// The screen of a terminal such as xterm: a grid of characters that programs draw on with escape sequences.
///
/// It knows the sequences that programs for `xterm-256color` use, and does not report the mouse. Lines have numbers that
/// stay the same while they scroll, so a selection or a scroll position can refer to them.
nonisolated struct TerminalScreen: Equatable, Sendable {
    struct Cell: Equatable, Sendable {
        var character: Character = " "
        var style = Style()
        /// Whether the wide character in the cell before covers this one.
        var isCovered = false
        /// Whether this is the last cell of a line that was too long and goes on in the next one.
        var isWrapped = false
    }

    struct Position: Equatable, Sendable {
        var row = 0
        var column = 0
    }

    private struct SavedCursor: Equatable {
        var position = Position()
        var style = Style()
        var usesLineDrawing = false
    }

    static let maximumScrollbackCount = 5_000
    private static let tabWidth = 8

    let size: TerminalSize
    private(set) var rows: [[Cell]]
    /// Lines that left the screen at its top, without the blank cells at their ends.
    private(set) var scrollback: [[Cell]] = []
    /// The number of the first line on the screen.
    private(set) var firstRowNumber = 0
    /// Its row counts from the top of the screen.
    private(set) var cursor = Position()
    private(set) var isCursorVisible = true
    /// Whether a program such as vim has a screen of its own, which disappears when it ends.
    private(set) var isAlternate = false
    /// Whether arrow keys send the sequences of the application mode.
    private(set) var usesApplicationCursorKeys = false
    private(set) var bracketsPastedText = false

    private var style = Style()
    private var scrollTop = 0
    private var scrollBottom: Int
    /// The last column is filled, and the next character goes to the next line.
    private var isWrapPending = false
    private var wrapsLines = true
    private var insertsCharacters = false
    private var usesOriginMode = false
    private var usesLineDrawing = false
    private var savedCursor = SavedCursor()
    /// What to go back to when a program leaves the alternate screen.
    private var mainRows: [[Cell]] = []
    private var mainCursor = SavedCursor()
    private var lastCharacter: Character = " "
    /// Answers to the program's questions that were not passed on yet.
    private var reply = Data()
    private var parser = TerminalParser()

    init(size: TerminalSize) {
        self.size = size
        scrollBottom = size.rows - 1
        rows = Array(repeating: Array(repeating: Cell(), count: size.columns), count: size.rows)
    }

    /// The text of each line without the spaces at its end.
    var lines: [String] {
        rows.map { Self.text(of: $0[...], keepsTrailingSpaces: false) }
    }

    /// The number of the oldest line that is still there. Programs with a screen of their own hide the older lines.
    var firstLineNumber: Int {
        isAlternate ? firstRowNumber : firstRowNumber - scrollback.count
    }

    /// The line number of the row that the cursor is in, and its column.
    var cursorLinePosition: Position {
        Position(row: firstRowNumber + cursor.row, column: cursor.column)
    }

    func cells(ofLine number: Int) -> [Cell] {
        if number >= firstRowNumber {
            return number < firstRowNumber + size.rows ? rows[number - firstRowNumber] : []
        }
        let index = number - (firstRowNumber - scrollback.count)
        return scrollback.indices.contains(index) ? scrollback[index] : []
    }

    /// The text between two positions whose rows are line numbers, without the one at `end`. Lines that were only
    /// broken because they were too long are joined again.
    func text(from start: Position, to end: Position) -> String {
        guard start.row <= end.row, end.row >= firstLineNumber else { return "" }
        var text = ""
        for number in max(start.row, firstLineNumber)...end.row {
            let cells = cells(ofLine: number)
            let first = number == start.row ? min(start.column, cells.count) : 0
            let last = number == end.row ? min(end.column, cells.count) : cells.count
            let isWrapped = cells.last?.isWrapped == true && number != end.row
            text += Self.text(of: cells[first..<max(first, last)], keepsTrailingSpaces: isWrapped)
            if number != end.row, !isWrapped {
                text += "\n"
            }
        }
        return text
    }

    private static func text(of cells: ArraySlice<Cell>, keepsTrailingSpaces: Bool) -> String {
        var end = cells.endIndex
        while !keepsTrailingSpaces, end > cells.startIndex, cells[end - 1].character == " " {
            end -= 1
        }
        var text = ""
        for index in cells.startIndex..<end where !cells[index].isCovered {
            text.append(cells[index].character)
        }
        return text
    }

    mutating func clearScrollback() {
        scrollback = []
    }

    mutating func append(_ data: Data) {
        for byte in data {
            guard let event = parser.parse(byte) else { continue }
            perform(event)
        }
    }

    /// Returns the answers to the program's questions and forgets them.
    mutating func takeReply() -> Data {
        defer { reply = Data() }
        return reply
    }
}

// MARK: - Commands

nonisolated extension TerminalScreen {
    private mutating func perform(_ event: TerminalParser.Event) {
        switch event {
        case .character(let scalar): put(scalar)
        case .control(let byte): performControl(byte)
        case .escape(let final, let intermediate): performEscape(final, intermediate: intermediate)
        case .controlSequence(let sequence): performControlSequence(sequence)
        }
    }

    private mutating func put(_ scalar: Unicode.Scalar) {
        let width = TerminalCharacters.width(of: scalar)
        if width == 0 {
            combine(scalar)
        } else {
            let lineDrawing = usesLineDrawing ? TerminalCharacters.lineDrawing[scalar] : nil
            put(lineDrawing ?? Character(scalar), width: width)
        }
    }

    private mutating func performControl(_ byte: UInt8) {
        switch byte {
        case 0x08: // Backspace
            cursor.column = max(cursor.column - 1, 0)
            isWrapPending = false
        case 0x09: // Tab
            moveToNextTabStop()
        case 0x0A...0x0C: // Line feed, and two others that work like it
            lineFeed()
        case 0x0D: // Return
            cursor.column = 0
            isWrapPending = false
        default:
            break
        }
    }

    private mutating func moveToNextTabStop() {
        cursor.column = min((cursor.column / Self.tabWidth + 1) * Self.tabWidth, size.columns - 1)
    }

    private mutating func performEscape(_ final: Character, intermediate: Character?) {
        switch (intermediate, final) {
        case ("(", _): // Choose letters or line drawing characters
            usesLineDrawing = final == "0"
        case ("#", "8"): // Fill the screen to test it
            rows = Array(repeating: Array(repeating: Cell(character: "E"), count: size.columns), count: size.rows)
        case (nil, "7"): // Save the cursor
            savedCursor = currentCursor
        case (nil, "8"): // Restore the cursor
            restore(savedCursor)
        case (nil, "D"): // Move down and scroll if necessary
            lineFeed()
        case (nil, "E"): // Next line
            cursor.column = 0
            lineFeed()
        case (nil, "M"): // Move up and scroll if necessary
            isWrapPending = false
            if cursor.row == scrollTop {
                scrollDown(from: scrollTop, by: 1)
            } else {
                cursor.row = max(cursor.row - 1, 0)
            }
        case (nil, "c"): // Reset
            reset()
        default:
            break
        }
    }

    private mutating func performControlSequence(_ sequence: TerminalParser.ControlSequence) {
        switch (sequence.prefix, sequence.intermediates, sequence.final) {
        case (nil, "", _):
            performStandard(sequence)
        case (nil, "!", "p"): // Soft reset
            softReset()
        case ("?", "", "h"), ("?", "", "l"): // Turn private modes on or off
            for value in sequence.values {
                setPrivateMode(value.first ?? 0, isOn: sequence.final == "h")
            }
        case ("?", "", "J"), ("?", "", "K"): // Erase, except for protected cells, which are not supported
            performStandard(sequence)
        case (">", "", "c"): // Which terminal is this?
            // Terminal answers the same, and programs then use only what both can do.
            answer("\u{1B}[>1;95;0c")
        default:
            break
        }
    }

    /// Sequences that every terminal knows. A missing count means 1, and rows and columns start at 1.
    private mutating func performStandard(_ sequence: TerminalParser.ControlSequence) {
        let count = max(sequence.value(0), 1)

        switch sequence.final {
        // Moving the cursor
        case "A": moveVertically(by: -count)
        case "B", "e": moveVertically(by: count)
        case "C", "a": moveTo(column: cursor.column + count)
        case "D": moveTo(column: cursor.column - count)
        case "E":
            moveVertically(by: count)
            moveTo(column: 0)
        case "F":
            moveVertically(by: -count)
            moveTo(column: 0)
        case "G", "`": moveTo(column: count - 1)
        case "d": moveTo(row: count - 1, column: cursor.column)
        case "H", "f": moveTo(row: count - 1, column: max(sequence.value(1), 1) - 1)
        case "I": for _ in 0..<min(count, size.columns) { moveToNextTabStop() }
        case "Z": moveTo(column: max((cursor.column - 1) / Self.tabWidth - (count - 1), 0) * Self.tabWidth)
        case "s": savedCursor = currentCursor
        case "u": restore(savedCursor)

        // Changing cells
        case "@": shiftCells(by: count)
        case "P": shiftCells(by: -count)
        case "X": erase(row: cursor.row, from: cursor.column, to: cursor.column + count)
        case "J": eraseDisplay(sequence.value(0))
        case "K": eraseLine(sequence.value(0))
        case "b": repeatLastCharacter(count: count)

        // Inserting, deleting, and scrolling lines
        case "L": shiftLines(by: count)
        case "M": shiftLines(by: -count)
        case "S": scrollUp(from: scrollTop, by: count, savesLines: true)
        case "T": scrollDown(from: scrollTop, by: count)
        case "r": setScrollingRegion(top: count, bottom: sequence.value(1))

        // Modes, styles, and questions
        case "h", "l":
            if sequence.values.contains([4]) { insertsCharacters = sequence.final == "h" }
        case "m": style.apply(sequence.values)
        case "c": answer("\u{1B}[?1;2c")
        case "n": reportStatus(sequence.value(0))
        default: break
        }
    }

    private mutating func reportStatus(_ question: Int) {
        switch question {
        case 5: // Is the terminal all right?
            answer("\u{1B}[0n")
        case 6: // Where is the cursor?
            let row = usesOriginMode ? cursor.row - scrollTop : cursor.row
            answer("\u{1B}[\(row + 1);\(cursor.column + 1)R")
        default:
            break
        }
    }

    private mutating func answer(_ text: String) {
        reply.append(Data(text.utf8))
    }
}

// MARK: - Modes

nonisolated extension TerminalScreen {
    /// Private modes are those that xterm and the terminals before it added to the standard.
    private mutating func setPrivateMode(_ mode: Int, isOn: Bool) {
        switch mode {
        case 1: usesApplicationCursorKeys = isOn
        // Rows count from the top of the scrolling region.
        case 6:
            usesOriginMode = isOn
            moveTo(row: 0, column: 0)
        case 7: wrapsLines = isOn
        case 25: isCursorVisible = isOn
        // Three generations of the same mode. Here, each of them clears the screen and saves the cursor.
        case 47, 1047, 1049: setAlternate(isOn)
        case 1048:
            if isOn { savedCursor = currentCursor } else { restore(savedCursor) }
        case 2004: bracketsPastedText = isOn
        default: break
        }
    }

    private mutating func setAlternate(_ isOn: Bool) {
        guard isOn != isAlternate else { return }
        isAlternate = isOn
        if isOn {
            mainRows = rows
            mainCursor = currentCursor
            rows = Array(repeating: blankRow, count: size.rows)
        } else {
            rows = mainRows
            mainRows = []
            restore(mainCursor)
        }
    }

    /// Starts over, but older output stays there to look at.
    private mutating func reset() {
        var screen = TerminalScreen(size: size)
        screen.scrollback = scrollback
        screen.firstRowNumber = firstRowNumber
        self = screen
    }

    private mutating func softReset() {
        style = Style()
        scrollTop = 0
        scrollBottom = size.rows - 1
        isCursorVisible = true
        wrapsLines = true
        insertsCharacters = false
        usesOriginMode = false
        usesLineDrawing = false
        usesApplicationCursorKeys = false
    }

    private var currentCursor: SavedCursor {
        SavedCursor(position: cursor, style: style, usesLineDrawing: usesLineDrawing)
    }

    private mutating func restore(_ saved: SavedCursor) {
        cursor = saved.position
        style = saved.style
        usesLineDrawing = saved.usesLineDrawing
        isWrapPending = false
    }
}

// MARK: - Drawing

nonisolated extension TerminalScreen {
    /// Erased cells take the current background, as in xterm.
    private var blank: Cell {
        var cell = Cell()
        cell.style.background = style.background
        return cell
    }

    private var blankRow: [Cell] {
        Array(repeating: blank, count: size.columns)
    }

    private mutating func put(_ character: Character, width: Int) {
        if isWrapPending || cursor.column + width > size.columns {
            if wrapsLines {
                rows[cursor.row][size.columns - 1].isWrapped = true
                cursor.column = 0
                lineFeed()
            } else {
                cursor.column = size.columns - width
            }
            isWrapPending = false
        }
        if insertsCharacters {
            shiftCells(by: width)
        }
        uncover(row: cursor.row, column: cursor.column)
        uncover(row: cursor.row, column: cursor.column + width)
        rows[cursor.row][cursor.column] = Cell(character: character, style: style)
        if width == 2 {
            rows[cursor.row][cursor.column + 1] = Cell(character: " ", style: style, isCovered: true)
        }
        lastCharacter = character
        cursor.column += width
        if cursor.column >= size.columns {
            cursor.column = size.columns - 1
            isWrapPending = wrapsLines
        }
    }

    private mutating func repeatLastCharacter(count: Int) {
        let character = lastCharacter
        let width = TerminalCharacters.width(of: character.unicodeScalars.first ?? " ")
        for _ in 0..<min(count, size.columns * size.rows) {
            put(character, width: width)
        }
    }

    /// Adds an accent or similar to the character before the cursor.
    private mutating func combine(_ scalar: Unicode.Scalar) {
        var column = isWrapPending ? cursor.column : cursor.column - 1
        guard column >= 0 else { return }
        if rows[cursor.row][column].isCovered, column > 0 { column -= 1 }
        let combined = String(rows[cursor.row][column].character) + String(Character(scalar))
        if combined.count == 1 {
            rows[cursor.row][column].character = Character(combined)
        }
    }

    /// Removes a wide character when its second half at `column` is about to lose the first one.
    private mutating func uncover(row: Int, column: Int) {
        guard column > 0, column < size.columns, rows[row][column].isCovered else { return }
        rows[row][column - 1].character = " "
        rows[row][column].isCovered = false
    }

    /// Moves to the next line, and scrolls when the cursor is at the end of the scrolling region.
    private mutating func lineFeed() {
        isWrapPending = false
        if cursor.row == scrollBottom {
            scrollUp(from: scrollTop, by: 1, savesLines: true)
        } else {
            cursor.row = min(cursor.row + 1, size.rows - 1)
        }
    }

    private mutating func scrollUp(from top: Int, by count: Int, savesLines: Bool = false) {
        for _ in 0..<min(count, scrollBottom - top + 1) {
            let row = rows.remove(at: top)
            if savesLines, top == 0, !isAlternate {
                addToScrollback(row)
            }
            rows.insert(blankRow, at: scrollBottom)
        }
    }

    private mutating func addToScrollback(_ row: [Cell]) {
        let end = (row.lastIndex { $0 != Cell() } ?? -1) + 1
        scrollback.append(Array(row[..<end]))
        firstRowNumber += 1
        // Removing many lines at once is much faster than removing one at a time.
        if scrollback.count > Self.maximumScrollbackCount + 500 {
            scrollback.removeFirst(scrollback.count - Self.maximumScrollbackCount)
        }
    }

    private mutating func scrollDown(from top: Int, by count: Int) {
        for _ in 0..<min(count, scrollBottom - top + 1) {
            rows.remove(at: scrollBottom)
            rows.insert(blankRow, at: top)
        }
    }

    /// Inserts blank lines at the cursor, or deletes lines when `count` is negative.
    private mutating func shiftLines(by count: Int) {
        guard (scrollTop...scrollBottom).contains(cursor.row) else { return }
        if count > 0 {
            scrollDown(from: cursor.row, by: count)
        } else {
            scrollUp(from: cursor.row, by: -count)
        }
        moveTo(column: 0)
    }

    /// Only the lines between these two scroll. They start at 1, and 0 stands for the last one.
    private mutating func setScrollingRegion(top: Int, bottom: Int) {
        let bottom = bottom == 0 ? size.rows : min(bottom, size.rows)
        guard top < bottom else { return }
        scrollTop = top - 1
        scrollBottom = bottom - 1
        moveTo(row: 0, column: 0)
    }

    private mutating func moveTo(row: Int? = nil, column: Int) {
        isWrapPending = false
        cursor.column = min(max(column, 0), size.columns - 1)
        guard let row else { return }
        cursor.row = usesOriginMode
            ? min(max(row + scrollTop, scrollTop), scrollBottom)
            : min(max(row, 0), size.rows - 1)
    }

    /// Stops at the edge of the scrolling region when the cursor is inside it.
    private mutating func moveVertically(by offset: Int) {
        isWrapPending = false
        let top = cursor.row >= scrollTop ? scrollTop : 0
        let bottom = cursor.row <= scrollBottom ? scrollBottom : size.rows - 1
        cursor.row = min(max(cursor.row + offset, top), bottom)
    }

    /// Inserts blank cells at the cursor, or removes cells when `count` is negative.
    private mutating func shiftCells(by count: Int) {
        isWrapPending = false
        let length = min(abs(count), size.columns - cursor.column)
        let blanks = Array(repeating: blank, count: length)
        uncover(row: cursor.row, column: cursor.column)
        if count > 0 {
            rows[cursor.row].removeLast(length)
            rows[cursor.row].insert(contentsOf: blanks, at: cursor.column)
        } else {
            uncover(row: cursor.row, column: cursor.column + length)
            rows[cursor.row].removeSubrange(cursor.column..<cursor.column + length)
            rows[cursor.row] += blanks
        }
    }

    private mutating func eraseDisplay(_ mode: Int) {
        switch mode {
        case 0: // From the cursor on
            eraseLine(0)
            for row in cursor.row + 1..<size.rows { rows[row] = blankRow }
        case 1: // Up to the cursor
            for row in 0..<cursor.row { rows[row] = blankRow }
            eraseLine(1)
        case 2: // Everything
            rows = Array(repeating: blankRow, count: size.rows)
        case 3: // What has scrolled off the screen
            clearScrollback()
        default:
            break
        }
    }

    /// The modes are the same as for the display.
    private mutating func eraseLine(_ mode: Int) {
        switch mode {
        case 0: erase(row: cursor.row, from: cursor.column, to: size.columns)
        case 1: erase(row: cursor.row, from: 0, to: cursor.column + 1)
        case 2: erase(row: cursor.row, from: 0, to: size.columns)
        default: break
        }
    }

    private mutating func erase(row: Int, from start: Int, to end: Int) {
        isWrapPending = false
        let end = min(end, size.columns)
        guard start < end else { return }
        uncover(row: row, column: start)
        uncover(row: row, column: end)
        for column in start..<end {
            rows[row][column] = blank
        }
    }
}
