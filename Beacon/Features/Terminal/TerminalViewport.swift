/// The part of a terminal's lines that the person looks at, and what they selected in it.
///
/// Rows of positions are line numbers, so scrolling and new output do not move the selection to other text.
nonisolated struct TerminalViewport {
    typealias Position = TerminalScreen.Position

    private(set) var screen: TerminalScreen
    /// The number of the line at the top while the person looks at older ones, or `nil` to follow the newest.
    private var topLineNumber: Int?
    /// Where the person started to select and where they are now, in any order.
    private var selection: (anchor: Position, head: Position)?

    init(screen: TerminalScreen) {
        self.screen = screen
    }

    /// Shows a newer state of the screen. The selection stays only while the selected text does.
    mutating func update(to newScreen: TerminalScreen) {
        if newScreen.isAlternate != screen.isAlternate {
            selection = nil
            topLineNumber = nil
        } else if let range = selectedRange, !isUnchanged(range, in: newScreen) {
            selection = nil
        }
        screen = newScreen
    }

    /// Lines above the screen never change, but the oldest ones disappear.
    private func isUnchanged(_ range: (start: Position, end: Position), in newScreen: TerminalScreen) -> Bool {
        guard range.start.row >= newScreen.firstLineNumber else { return false }
        let start = range.start.row < screen.firstRowNumber ? Position(row: screen.firstRowNumber) : range.start
        return screen.text(from: start, to: range.end) == newScreen.text(from: start, to: range.end)
    }

    // MARK: - Scrolling

    var firstVisibleLineNumber: Int {
        guard let topLineNumber, topLineNumber < screen.firstRowNumber else { return screen.firstRowNumber }
        return max(topLineNumber, screen.firstLineNumber)
    }

    var showsNewestLines: Bool {
        firstVisibleLineNumber == screen.firstRowNumber
    }

    /// Where the visible lines are among all of them, from 0 for the oldest to 1 for the newest, and which share of
    /// them is visible.
    var scrollPosition: (position: Double, visibleShare: Double) {
        let hiddenCount = screen.firstRowNumber - screen.firstLineNumber
        guard hiddenCount > 0 else { return (1, 1) }
        return (
            Double(firstVisibleLineNumber - screen.firstLineNumber) / Double(hiddenCount),
            Double(screen.size.rows) / Double(hiddenCount + screen.size.rows)
        )
    }

    func cells(inRow row: Int) -> [TerminalScreen.Cell] {
        screen.cells(ofLine: firstVisibleLineNumber + row)
    }

    /// Scrolls towards older lines when `count` is negative.
    mutating func scroll(by count: Int) {
        let number = max(firstVisibleLineNumber + count, screen.firstLineNumber)
        topLineNumber = number < screen.firstRowNumber ? number : nil
    }

    /// Goes back to the newest lines and selects nothing, as typing does.
    mutating func reset() {
        topLineNumber = nil
        selection = nil
    }

    // MARK: - Selection

    /// The position of a cell on the page, or of the closest one when it is outside.
    func position(row: Int, column: Int) -> Position {
        Position(
            row: firstVisibleLineNumber + min(max(row, 0), screen.size.rows - 1),
            column: min(max(column, 0), screen.size.columns)
        )
    }

    mutating func startSelection(at position: Position) {
        selection = (position, position)
    }

    mutating func extendSelection(to position: Position) {
        selection?.head = position
    }

    /// A path or an address counts as one word.
    mutating func selectWord(at position: Position) {
        let cells = screen.cells(ofLine: position.row)
        func isPartOfWord(_ column: Int) -> Bool {
            guard cells.indices.contains(column) else { return false }
            return cells[column].isCovered || !" \"'`()[]{}<>|;,".contains(cells[column].character)
        }
        var start = position.column
        var end = position.column
        while isPartOfWord(end) { end += 1 }
        while end > position.column, isPartOfWord(start - 1) { start -= 1 }
        selection = (Position(row: position.row, column: start), Position(row: position.row, column: end))
    }

    mutating func selectLine(at position: Position) {
        selection = (Position(row: position.row), Position(row: position.row, column: screen.size.columns))
    }

    mutating func selectAll() {
        selection = (
            Position(row: screen.firstLineNumber),
            Position(row: screen.firstRowNumber + screen.size.rows - 1, column: screen.size.columns)
        )
    }

    /// `nil` when nothing is selected.
    var selectedText: String? {
        guard let range = selectedRange else { return nil }
        let text = screen.text(from: range.start, to: range.end)
        return text.isEmpty ? nil : text
    }

    /// The selected columns in a row on the page.
    func selectedColumns(inRow row: Int) -> Range<Int>? {
        let number = firstVisibleLineNumber + row
        guard let range = selectedRange, (range.start.row...range.end.row).contains(number) else { return nil }
        let start = number == range.start.row ? range.start.column : 0
        let end = number == range.end.row ? range.end.column : screen.size.columns
        return start..<max(start, end)
    }

    /// The ends of the selection in reading order.
    private var selectedRange: (start: Position, end: Position)? {
        guard let (anchor, head) = selection, anchor != head else { return nil }
        return (anchor.row, anchor.column) < (head.row, head.column) ? (anchor, head) : (head, anchor)
    }
}
