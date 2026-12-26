import Foundation

/// Lines have numbers that stay the same while they scroll, so a selection or a scroll position can refer to them.
nonisolated struct TerminalScreen: Equatable, Sendable {
    private typealias ControlByte = TerminalParser.ControlByte

    struct Cell: Equatable, Sendable {
        var character: Character = " "
        var style = Style()
        /// Whether the wide character in the cell before covers this one.
        var isCovered = false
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

    private struct MainScreen: Equatable {
        let grid: TerminalGrid
        let cursor: SavedCursor
    }

    private enum PrivateMode: Int {
        case applicationCursorKeys = 1
        case origin = 6
        case lineWrapping = 7
        case visibleCursor = 25
        case alternateScreen = 47
        case clearedAlternateScreen = 1047
        case savedCursor = 1048
        case alternateScreenAndSavedCursor = 1049
        case bracketedPaste = 2004
    }

    private enum EraseExtent: Int {
        case fromCursor = 0
        case toCursor = 1
        case everything = 2
        case scrollback = 3
    }

    static let maximumScrollbackCount = 5_000
    /// Removing many lines at once is much faster than removing one at a time.
    private static let scrollbackTrimCount = 500
    private static let tabWidth = 8
    private static let insertMode = 4

    private var grid: TerminalGrid
    private(set) var scrollback: [[Cell]] = []
    private(set) var firstRowNumber = 0
    /// Its row counts from the top of the screen.
    private(set) var cursor = Position()
    private(set) var isCursorVisible = true
    private(set) var usesApplicationCursorKeys = false
    private(set) var bracketsPastedText = false

    private var style = Style()
    private var scrollTop = 0
    private var scrollBottom: Int
    private var isWrapPending = false
    private var wrapsLines = true
    private var insertsCharacters = false
    private var usesOriginMode = false
    private var usesLineDrawing = false
    private var savedCursor = SavedCursor()
    private var mainScreen: MainScreen?
    private var lastCharacter: Character = " "
    private var reply = Data()
    private var parser = TerminalParser()

    init(size: TerminalSize) {
        grid = TerminalGrid(size: size)
        scrollBottom = size.rows - 1
    }

    var size: TerminalSize {
        grid.size
    }

    var rows: [[Cell]] {
        grid.rows
    }

    var isAlternate: Bool {
        mainScreen != nil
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
        case ControlByte.backspace:
            moveTo(column: cursor.column - 1)
        case ControlByte.tab:
            moveToNextTabStop()
        case ControlByte.lineFeed, ControlByte.verticalTab, ControlByte.formFeed:
            lineFeed()
        case ControlByte.carriageReturn:
            moveTo(column: 0)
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
            grid = TerminalGrid(size: size, filledWith: Cell(character: "E"))
        case (nil, "7"): // Save the cursor
            savedCursor = currentCursor
        case (nil, "8"): // Restore the cursor
            restore(savedCursor)
        case (nil, "D"): // Move down and scroll if necessary
            lineFeed()
        case (nil, "E"): // Next line
            moveTo(column: 0)
            lineFeed()
        case (nil, "M"): // Move up and scroll if necessary
            reverseLineFeed()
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
                setPrivateMode(PrivateMode(rawValue: value.first ?? 0), isOn: sequence.final == "h")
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

    /// A missing count means 1, and rows and columns start at 1.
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
        case "@": insertCells(count)
        case "P": deleteCells(count)
        case "X": eraseCells(cursor.column..<cursor.column + count)
        case "J": eraseDisplay(EraseExtent(rawValue: sequence.value(0)))
        case "K": eraseLine(EraseExtent(rawValue: sequence.value(0)))
        case "b": repeatLastCharacter(count: count)

        // Inserting, deleting, and scrolling lines
        case "L": insertLines(count)
        case "M": deleteLines(count)
        case "S": scrollUp(from: scrollTop, by: count, savesLines: true)
        case "T": scrollDown(from: scrollTop, by: count)
        case "r": setScrollingRegion(top: count, bottom: sequence.value(1))

        // Modes, styles, and questions
        case "h", "l":
            if sequence.values.contains([Self.insertMode]) { insertsCharacters = sequence.final == "h" }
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
    private mutating func setPrivateMode(_ mode: PrivateMode?, isOn: Bool) {
        switch mode {
        case .applicationCursorKeys: usesApplicationCursorKeys = isOn
        // Rows count from the top of the scrolling region.
        case .origin:
            usesOriginMode = isOn
            moveTo(row: 0, column: 0)
        case .lineWrapping: wrapsLines = isOn
        case .visibleCursor: isCursorVisible = isOn
        // Three generations of the same mode. Here, each of them clears the screen and saves the cursor.
        case .alternateScreen, .clearedAlternateScreen, .alternateScreenAndSavedCursor: setAlternate(isOn)
        case .savedCursor:
            if isOn { savedCursor = currentCursor } else { restore(savedCursor) }
        case .bracketedPaste: bracketsPastedText = isOn
        case nil: break
        }
    }

    private mutating func setAlternate(_ isOn: Bool) {
        guard isOn != isAlternate else { return }
        if let mainScreen {
            grid = mainScreen.grid
            restore(mainScreen.cursor)
            self.mainScreen = nil
        } else {
            mainScreen = MainScreen(grid: grid, cursor: currentCursor)
            grid = TerminalGrid(size: size, filledWith: blank)
        }
    }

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

    private mutating func put(_ character: Character, width: Int) {
        if isWrapPending || cursor.column + width > size.columns {
            if wrapsLines {
                grid.markAsWrapped(row: cursor.row)
                cursor.column = 0
                lineFeed()
            } else {
                cursor.column = size.columns - width
            }
            isWrapPending = false
        }
        if insertsCharacters {
            insertCells(width)
        }
        grid.put(character, width: width, style: style, at: cursor)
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

    private mutating func combine(_ scalar: Unicode.Scalar) {
        let column = isWrapPending ? cursor.column : cursor.column - 1
        guard column >= 0 else { return }
        grid.combine(scalar, at: Position(row: cursor.row, column: column))
    }

    private mutating func lineFeed() {
        isWrapPending = false
        if cursor.row == scrollBottom {
            scrollUp(from: scrollTop, by: 1, savesLines: true)
        } else {
            cursor.row = min(cursor.row + 1, size.rows - 1)
        }
    }

    private mutating func reverseLineFeed() {
        isWrapPending = false
        if cursor.row == scrollTop {
            scrollDown(from: scrollTop, by: 1)
        } else {
            cursor.row = max(cursor.row - 1, 0)
        }
    }

    private mutating func scrollUp(from top: Int, by count: Int, savesLines: Bool = false) {
        for _ in 0..<min(count, scrollBottom - top + 1) {
            let row = grid.scrollUp(top...scrollBottom, filledWith: blank)
            if savesLines, top == 0, !isAlternate {
                addToScrollback(row)
            }
        }
    }

    private mutating func addToScrollback(_ row: [Cell]) {
        let end = (row.lastIndex { $0 != Cell() } ?? -1) + 1
        scrollback.append(Array(row[..<end]))
        firstRowNumber += 1
        if scrollback.count > Self.maximumScrollbackCount + Self.scrollbackTrimCount {
            scrollback.removeFirst(scrollback.count - Self.maximumScrollbackCount)
        }
    }

    private mutating func scrollDown(from top: Int, by count: Int) {
        for _ in 0..<min(count, scrollBottom - top + 1) {
            grid.scrollDown(top...scrollBottom, filledWith: blank)
        }
    }

    private mutating func insertLines(_ count: Int) {
        guard (scrollTop...scrollBottom).contains(cursor.row) else { return }
        scrollDown(from: cursor.row, by: count)
        moveTo(column: 0)
    }

    private mutating func deleteLines(_ count: Int) {
        guard (scrollTop...scrollBottom).contains(cursor.row) else { return }
        scrollUp(from: cursor.row, by: count)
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

    private mutating func moveVertically(by offset: Int) {
        isWrapPending = false
        let top = cursor.row >= scrollTop ? scrollTop : 0
        let bottom = cursor.row <= scrollBottom ? scrollBottom : size.rows - 1
        cursor.row = min(max(cursor.row + offset, top), bottom)
    }

    private mutating func insertCells(_ count: Int) {
        isWrapPending = false
        grid.insertCells(count, at: cursor, filledWith: blank)
    }

    private mutating func deleteCells(_ count: Int) {
        isWrapPending = false
        grid.deleteCells(count, at: cursor, filledWith: blank)
    }

    private mutating func eraseCells(_ columns: Range<Int>) {
        isWrapPending = false
        grid.erase(columns, inRow: cursor.row, with: blank)
    }

    private mutating func eraseLine(_ extent: EraseExtent?) {
        switch extent {
        case .fromCursor: eraseCells(cursor.column..<size.columns)
        case .toCursor: eraseCells(0..<cursor.column + 1)
        case .everything: eraseCells(0..<size.columns)
        case .scrollback, nil: break
        }
    }

    private mutating func eraseDisplay(_ extent: EraseExtent?) {
        switch extent {
        case .fromCursor:
            eraseLine(.fromCursor)
            grid.eraseRows(cursor.row + 1..<size.rows, with: blank)
        case .toCursor:
            grid.eraseRows(0..<cursor.row, with: blank)
            eraseLine(.toCursor)
        case .everything:
            grid.eraseRows(0..<size.rows, with: blank)
        case .scrollback:
            clearScrollback()
        case nil:
            break
        }
    }
}
