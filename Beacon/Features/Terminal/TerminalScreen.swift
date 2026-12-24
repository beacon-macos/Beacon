import Foundation

/// The screen of a terminal such as xterm: a grid of characters that programs draw on with escape sequences.
///
/// It knows the sequences that programs for `xterm-256color` use, and does not report the mouse. Lines have numbers that
/// stay the same while they scroll, so a selection or a scroll position can refer to them.
nonisolated struct TerminalScreen: Equatable, Sendable {
    enum Color: Hashable, Sendable {
        /// One of 256 colors, of which the first 16 belong to the theme.
        case indexed(UInt8)
        case rgb(UInt32)
    }

    struct Style: Hashable, Sendable {
        var foreground: Color?
        var background: Color?
        var isBold = false
        var isFaint = false
        var isItalic = false
        var isUnderlined = false
        var isInverse = false
        var isHidden = false
        var isStruckThrough = false
    }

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

    let size: TerminalSize
    private(set) var rows: [[Cell]]
    /// Lines that left the screen at its top, without the blank cells at their ends.
    private(set) var scrollback: [[Cell]] = []
    /// The number of the first line on the screen.
    private(set) var firstRowNumber = 0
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
    private var mainRows: [[Cell]] = []
    private var mainCursor = SavedCursor()
    private var lastCharacter: Character = " "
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
        let width = Self.width(of: scalar)
        if width == 0 {
            combine(scalar)
        } else {
            put(usesLineDrawing ? Self.lineDrawing[scalar] ?? Character(scalar) : Character(scalar), width: width)
        }
    }

    private mutating func performControl(_ byte: UInt8) {
        switch byte {
        case 0x08:
            cursor.column = max(cursor.column - 1, 0)
            isWrapPending = false
        case 0x09:
            cursor.column = min((cursor.column / 8 + 1) * 8, size.columns - 1)
        case 0x0A...0x0C:
            lineFeed()
        case 0x0D:
            cursor.column = 0
            isWrapPending = false
        default:
            break
        }
    }

    private mutating func performEscape(_ final: Character, intermediate: Character?) {
        switch (intermediate, final) {
        case ("(", _):
            usesLineDrawing = final == "0"
        case ("#", "8"):
            rows = Array(repeating: Array(repeating: Cell(character: "E"), count: size.columns), count: size.rows)
        case (nil, "7"):
            savedCursor = currentCursor
        case (nil, "8"):
            restore(savedCursor)
        case (nil, "D"):
            lineFeed()
        case (nil, "E"):
            cursor.column = 0
            lineFeed()
        case (nil, "M"):
            isWrapPending = false
            if cursor.row == scrollTop {
                scrollDown(from: scrollTop, by: 1)
            } else {
                cursor.row = max(cursor.row - 1, 0)
            }
        case (nil, "c"):
            reset()
        default:
            break
        }
    }

    private mutating func performControlSequence(_ sequence: TerminalParser.ControlSequence) {
        switch (sequence.prefix, sequence.intermediates, sequence.final) {
        case (nil, "", _):
            performStandard(sequence)
        case (nil, "!", "p"):
            softReset()
        case ("?", "", "h"), ("?", "", "l"):
            for value in sequence.values {
                setPrivateMode(value.first ?? 0, isOn: sequence.final == "h")
            }
        case ("?", "", "J"), ("?", "", "K"):
            performStandard(sequence)
        case (">", "", "c"):
            // Terminal answers the same, and programs then use only what both can do.
            answer("\u{1B}[>1;95;0c")
        default:
            break
        }
    }

    private mutating func performStandard(_ sequence: TerminalParser.ControlSequence) {
        let count = max(sequence.value(0), 1)

        switch sequence.final {
        case "@": shiftCells(by: count)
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
        case "H", "f": moveTo(row: count - 1, column: max(sequence.value(1), 1) - 1)
        case "I": for _ in 0..<min(count, size.columns) { performControl(0x09) }
        case "J": eraseDisplay(sequence.value(0))
        case "K": eraseLine(sequence.value(0))
        case "L", "M":
            guard (scrollTop...scrollBottom).contains(cursor.row) else { return }
            if sequence.final == "L" {
                scrollDown(from: cursor.row, by: count)
            } else {
                scrollUp(from: cursor.row, by: count)
            }
            moveTo(column: 0)
        case "P": shiftCells(by: -count)
        case "S": scrollUp(from: scrollTop, by: count, savesLines: true)
        case "T": scrollDown(from: scrollTop, by: count)
        case "X": erase(row: cursor.row, from: cursor.column, to: cursor.column + count)
        case "Z": moveTo(column: max((cursor.column - 1) / 8 - (count - 1), 0) * 8)
        case "b":
            let character = lastCharacter
            for _ in 0..<min(count, size.columns * size.rows) {
                put(character, width: Self.width(of: character.unicodeScalars.first ?? " "))
            }
        case "c": answer("\u{1B}[?1;2c")
        case "d": moveTo(row: count - 1, column: cursor.column)
        case "h", "l":
            if sequence.values.contains([4]) { insertsCharacters = sequence.final == "h" }
        case "m": setStyle(sequence.values)
        case "n":
            if sequence.value(0) == 5 { answer("\u{1B}[0n") }
            if sequence.value(0) == 6 {
                let row = usesOriginMode ? cursor.row - scrollTop : cursor.row
                answer("\u{1B}[\(row + 1);\(cursor.column + 1)R")
            }
        case "r":
            let bottom = sequence.value(1) == 0 ? size.rows : min(sequence.value(1), size.rows)
            guard count < bottom else { return }
            scrollTop = count - 1
            scrollBottom = bottom - 1
            moveTo(row: 0, column: 0)
        case "s": savedCursor = currentCursor
        case "u": restore(savedCursor)
        default: break
        }
    }

    private mutating func answer(_ text: String) {
        reply.append(Data(text.utf8))
    }
}

// MARK: - Modes and styles

nonisolated extension TerminalScreen {
    private mutating func setPrivateMode(_ mode: Int, isOn: Bool) {
        switch mode {
        case 1: usesApplicationCursorKeys = isOn
        case 6:
            usesOriginMode = isOn
            moveTo(row: 0, column: 0)
        case 7: wrapsLines = isOn
        case 25: isCursorVisible = isOn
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

    private mutating func setStyle(_ values: [[Int]]) {
        var index = 0
        while index < values.count {
            let parts = values[index]
            let code = parts.first ?? 0
            index += 1
            switch code {
            case 0: style = Style()
            case 1: style.isBold = true
            case 2: style.isFaint = true
            case 3: style.isItalic = true
            case 4: style.isUnderlined = parts.count < 2 || parts[1] != 0
            case 7: style.isInverse = true
            case 8: style.isHidden = true
            case 9: style.isStruckThrough = true
            case 21: style.isUnderlined = true
            case 22:
                style.isBold = false
                style.isFaint = false
            case 23: style.isItalic = false
            case 24: style.isUnderlined = false
            case 27: style.isInverse = false
            case 28: style.isHidden = false
            case 29: style.isStruckThrough = false
            case 30...37: style.foreground = .indexed(UInt8(code - 30))
            case 39: style.foreground = nil
            case 40...47: style.background = .indexed(UInt8(code - 40))
            case 49: style.background = nil
            case 90...97: style.foreground = .indexed(UInt8(code - 90 + 8))
            case 100...107: style.background = .indexed(UInt8(code - 100 + 8))
            case 38, 48, 58:
                let color: Color?
                if parts.count > 1 {
                    color = Self.color(from: Array(parts.dropFirst()))
                } else {
                    let rest = values[index...].map { $0.first ?? 0 }
                    let length = rest.first == 5 ? 2 : rest.first == 2 ? 4 : 1
                    color = Self.color(from: Array(rest.prefix(length)))
                    index = min(index + length, values.count)
                }
                if code == 38 { style.foreground = color }
                if code == 48 { style.background = color }
            default: break
            }
        }
    }

    /// `5;n` or `2;r;g;b`, which may have a color space before the red part when colons separate it.
    private static func color(from parts: [Int]) -> Color? {
        if parts.first == 5, parts.count >= 2 {
            return .indexed(UInt8(clamping: parts[1]))
        }
        guard parts.first == 2, parts.count >= 4 else { return nil }
        return .rgb(parts.suffix(3).reduce(0) { $0 << 8 | UInt32(UInt8(clamping: $1)) })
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
        case 0:
            eraseLine(0)
            for row in cursor.row + 1..<max(size.rows, cursor.row + 1) { rows[row] = blankRow }
        case 1:
            for row in 0..<cursor.row { rows[row] = blankRow }
            eraseLine(1)
        case 2:
            rows = Array(repeating: blankRow, count: size.rows)
        case 3:
            clearScrollback()
        default:
            break
        }
    }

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

// MARK: - Characters

nonisolated extension TerminalScreen {
    /// The line drawing characters of the VT100, which programs draw borders with.
    private static let lineDrawing: [Unicode.Scalar: Character] = Dictionary(
        uniqueKeysWithValues: zip("`afgjklmnopqrstuvwxyz{|}~".unicodeScalars, "◆▒°±┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·")
    )

    /// The number of cells a character takes: 0 when it changes the one before it, and 2 for East Asian ones and emoji.
    static func width(of scalar: Unicode.Scalar) -> Int {
        let value = scalar.value
        if value < 0x300 { return 1 }
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .enclosingMark, .format: return 0
        default: break
        }
        switch value {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0xA4CF, 0xA960...0xA97F, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x20000...0x3FFFD:
            return 2
        default:
            return scalar.properties.isEmojiPresentation ? 2 : 1
        }
    }
}
