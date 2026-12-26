nonisolated struct TerminalGrid: Equatable, Sendable {
    typealias Cell = TerminalScreen.Cell
    typealias Position = TerminalScreen.Position

    let size: TerminalSize
    private(set) var rows: [[Cell]]

    init(size: TerminalSize, filledWith cell: Cell = Cell()) {
        self.size = size
        rows = Array(repeating: Array(repeating: cell, count: size.columns), count: size.rows)
    }

    // MARK: - Characters

    mutating func put(_ character: Character, width: Int, style: TerminalScreen.Style, at position: Position) {
        removeWideCharacter(covering: position)
        removeWideCharacter(covering: Position(row: position.row, column: position.column + width))
        rows[position.row][position.column] = Cell(character: character, style: style)
        if width == 2 {
            rows[position.row][position.column + 1] = Cell(style: style, isCovered: true)
        }
    }

    mutating func combine(_ scalar: Unicode.Scalar, at position: Position) {
        let isCovered = rows[position.row][position.column].isCovered
        let column = isCovered && position.column > 0 ? position.column - 1 : position.column
        let combined = String(rows[position.row][column].character) + String(Character(scalar))
        if combined.count == 1 {
            rows[position.row][column].character = Character(combined)
        }
    }

    mutating func markAsWrapped(row: Int) {
        rows[row][size.columns - 1].isWrapped = true
    }

    private mutating func removeWideCharacter(covering position: Position) {
        let (row, column) = (position.row, position.column)
        guard column > 0, column < size.columns, rows[row][column].isCovered else { return }
        rows[row][column - 1].character = " "
        rows[row][column].isCovered = false
    }

    // MARK: - Parts of a row

    mutating func insertCells(_ count: Int, at position: Position, filledWith blank: Cell) {
        let count = min(count, size.columns - position.column)
        removeWideCharacter(covering: position)
        rows[position.row].removeLast(count)
        rows[position.row].insert(contentsOf: repeatElement(blank, count: count), at: position.column)
    }

    mutating func deleteCells(_ count: Int, at position: Position, filledWith blank: Cell) {
        let end = min(position.column + count, size.columns)
        removeWideCharacter(covering: position)
        removeWideCharacter(covering: Position(row: position.row, column: end))
        rows[position.row].removeSubrange(position.column..<end)
        rows[position.row].append(contentsOf: repeatElement(blank, count: end - position.column))
    }

    mutating func erase(_ columns: Range<Int>, inRow row: Int, with blank: Cell) {
        let columns = columns.clamped(to: 0..<size.columns)
        removeWideCharacter(covering: Position(row: row, column: columns.lowerBound))
        removeWideCharacter(covering: Position(row: row, column: columns.upperBound))
        for column in columns {
            rows[row][column] = blank
        }
    }

    // MARK: - Rows

    mutating func eraseRows(_ range: Range<Int>, with blank: Cell) {
        for row in range {
            rows[row] = blankRow(of: blank)
        }
    }

    mutating func scrollUp(_ region: ClosedRange<Int>, filledWith blank: Cell) -> [Cell] {
        let removedRow = rows.remove(at: region.lowerBound)
        rows.insert(blankRow(of: blank), at: region.upperBound)
        return removedRow
    }

    mutating func scrollDown(_ region: ClosedRange<Int>, filledWith blank: Cell) {
        rows.remove(at: region.upperBound)
        rows.insert(blankRow(of: blank), at: region.lowerBound)
    }

    private func blankRow(of blank: Cell) -> [Cell] {
        Array(repeating: blank, count: size.columns)
    }
}
