nonisolated extension TerminalScreen {
    var lines: [String] {
        rows.map { Self.text(of: $0[...], keepsTrailingSpaces: false) }
    }

    var firstLineNumber: Int {
        isAlternate ? firstRowNumber : firstRowNumber - scrollback.count
    }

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
}
