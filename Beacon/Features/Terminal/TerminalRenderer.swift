import AppKit

/// Draws the visible lines of the terminal with the selection and the cursor.
struct TerminalRenderer {
    let viewport: TerminalViewport
    /// Typed text that still waits for further keys.
    let markedText: String
    let hasKeyboard: Bool
    let bounds: NSRect

    private var screen: TerminalScreen {
        viewport.screen
    }

    func draw() {
        for row in 0..<screen.size.rows {
            draw(viewport.cells(inRow: row), inRow: row)
        }
        drawSelection()
        if viewport.showsNewestLines {
            drawCursor()
        } else {
            drawScrollIndicator()
        }
    }

    private func drawSelection() {
        BeaconColor.accent.dynamicNSColor.withAlphaComponent(0.3).setFill()
        for row in 0..<screen.size.rows {
            guard let columns = viewport.selectedColumns(inRow: row) else { continue }
            TerminalMetrics.frame(row: row, column: columns.lowerBound, width: columns.count).fill(using: .sourceOver)
        }
    }

    private func drawScrollIndicator() {
        let (position, visibleShare) = viewport.scrollPosition
        let height = max(bounds.height * visibleShare, 20)
        BeaconColor.muted.dynamicNSColor.withAlphaComponent(0.6).setFill()
        NSRect(x: bounds.width - 5, y: (bounds.height - height) * position, width: 3, height: height)
            .fill(using: .sourceOver)
    }

    /// Draws cells with the same style together. Other letters than Latin ones may be wider, so each gets its own place.
    private func draw(_ cells: [TerminalScreen.Cell], inRow row: Int) {
        var start = 0
        while start < cells.count {
            let style = cells[start].style
            let isPlain = cells[start].character.isASCII
            var end = start + 1
            while end < cells.count, cells[end].style == style,
                  cells[end].isCovered || (isPlain && cells[end].character.isASCII) {
                end += 1
            }
            draw(cells[start..<end], style: style, row: row)
            start = end
        }
    }

    private func draw(_ cells: ArraySlice<TerminalScreen.Cell>, style: TerminalScreen.Style, row: Int) {
        let frame = TerminalMetrics.frame(row: row, column: cells.startIndex, width: cells.count)
        if let background = backgroundColor(of: style) {
            background.setFill()
            frame.fill()
        }
        let text = String(cells.filter { !$0.isCovered }.map(\.character))
        guard !style.isHidden, style.isUnderlined || style.isStruckThrough || text.contains(where: { $0 != " " }) else {
            return
        }
        text.draw(at: frame.origin, withAttributes: attributes(of: style, color: foregroundColor(of: style)))
    }

    /// A block, or only its outline while another view has the keyboard. Text that is being composed covers it.
    private func drawCursor() {
        guard screen.isCursorVisible else { return }
        let cell = screen.rows[screen.cursor.row][screen.cursor.column]
        let isWide = screen.cursor.column + 1 < screen.size.columns
            && screen.rows[screen.cursor.row][screen.cursor.column + 1].isCovered
        let frame = TerminalMetrics.frame(row: screen.cursor.row, column: screen.cursor.column, width: isWide ? 2 : 1)
        guard markedText.isEmpty else {
            drawMarkedText(at: frame.origin)
            return
        }
        BeaconColor.accent.dynamicNSColor.set()
        guard hasKeyboard else {
            frame.insetBy(dx: 0.5, dy: 0.5).frame()
            return
        }
        frame.fill()
        String(cell.character)
            .draw(at: frame.origin, withAttributes: attributes(of: cell.style, color: BeaconColor.canvas.dynamicNSColor))
    }

    private func drawMarkedText(at origin: NSPoint) {
        let attributes = attributes(of: .init(isUnderlined: true), color: BeaconColor.ink.dynamicNSColor)
        BeaconColor.canvas.dynamicNSColor.setFill()
        NSRect(origin: origin, size: markedText.size(withAttributes: attributes)).fill()
        markedText.draw(at: origin, withAttributes: attributes)
    }

    private func attributes(of style: TerminalScreen.Style, color: NSColor) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: style.isBold ? TerminalMetrics.boldFont : TerminalMetrics.font,
            .foregroundColor: color
        ]
        if style.isItalic { attributes[.obliqueness] = 0.2 }
        if style.isUnderlined { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if style.isStruckThrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return attributes
    }

    private func foregroundColor(of style: TerminalScreen.Style) -> NSColor {
        let color = style.isInverse
            ? style.background?.nsColor ?? BeaconColor.canvas.dynamicNSColor
            : style.foreground?.nsColor ?? BeaconColor.ink.dynamicNSColor
        return style.isFaint ? color.withAlphaComponent(0.6) : color
    }

    private func backgroundColor(of style: TerminalScreen.Style) -> NSColor? {
        style.isInverse ? style.foreground?.nsColor ?? BeaconColor.ink.dynamicNSColor : style.background?.nsColor
    }
}

private extension Character {
    var isASCII: Bool { asciiValue != nil }
}
