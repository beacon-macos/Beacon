import AppKit
import SwiftUI

/// The screen of a program such as vim, which gets every key that is typed.
struct TerminalScreenView: NSViewRepresentable {
    let screen: TerminalScreen
    let onInput: (String) -> Void
    /// Handles keys that belong to the launcher, such as ⌘K. Returns whether the key was used.
    let onLauncherKey: (NSEvent) -> Bool

    func makeNSView(context: Context) -> TerminalScreenNSView {
        TerminalScreenNSView(screen: screen)
    }

    func updateNSView(_ view: TerminalScreenNSView, context: Context) {
        view.onInput = onInput
        view.onLauncherKey = onLauncherKey
        view.show(screen)
    }
}

/// The font and the size of a cell, from which follows how many of them fit on the page.
enum TerminalMetrics {
    /// What the launcher's window has left between the search field and the footer.
    static let pageSize = CGSize(width: 720, height: 412)
    static let inset: CGFloat = 14
    static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    static let boldFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
    static let cellSize = CGSize(
        width: ("0" as NSString).size(withAttributes: [.font: font]).width,
        height: ceil(font.ascender - font.descender + font.leading)
    )

    static let screenSize = TerminalSize(
        columns: Int((pageSize.width - 2 * inset) / cellSize.width),
        rows: Int((pageSize.height - inset) / cellSize.height)
    )
}

final class TerminalScreenNSView: NSView {
    var onInput: ((String) -> Void)?
    var onLauncherKey: ((NSEvent) -> Bool)?
    private var screen: TerminalScreen
    private var scrollDistance: CGFloat = 0

    init(screen: TerminalScreen) {
        self.screen = screen
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.textArea)
        setAccessibilityLabel("Terminal screen")
        setAccessibilityIdentifier("terminalScreen")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ screen: TerminalScreen) {
        guard screen != self.screen else { return }
        self.screen = screen
        needsDisplay = true
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // The search field gives up the keyboard only after it leaves the window.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            window?.makeFirstResponder(self)
        }
    }

    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    override func accessibilityValue() -> Any? {
        screen.lines.joined(separator: "\n")
    }

    // MARK: - Input

    override func keyDown(with event: NSEvent) {
        if onLauncherKey?(event) == true { return }
        guard !event.modifierFlags.contains(.command) else {
            super.keyDown(with: event)
            return
        }
        let input = TerminalKeys.input(for: event, usesApplicationCursorKeys: screen.usesApplicationCursorKeys)
        if let input {
            onInput?(input)
        }
    }

    /// ⌘. and other ways to cancel arrive here instead of `keyDown`.
    override func cancelOperation(_ sender: Any?) {
        onInput?("\u{1B}")
    }

    @objc func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        onInput?(TerminalKeys.input(forPasted: text, isBracketed: screen.bracketsPastedText))
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    /// Programs with a screen of their own scroll with the arrow keys.
    override func scrollWheel(with event: NSEvent) {
        guard screen.isAlternate else { return }
        scrollDistance += event.hasPreciseScrollingDeltas
            ? event.scrollingDeltaY
            : event.scrollingDeltaY * TerminalMetrics.cellSize.height
        let lineCount = Int(scrollDistance / TerminalMetrics.cellSize.height)
        guard lineCount != 0 else { return }
        scrollDistance -= CGFloat(lineCount) * TerminalMetrics.cellSize.height
        let key = (screen.usesApplicationCursorKeys ? "\u{1B}O" : "\u{1B}[") + (lineCount > 0 ? "A" : "B")
        onInput?(String(repeating: key, count: abs(lineCount)))
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        for (row, cells) in screen.rows.enumerated() {
            draw(cells, inRow: row)
        }
        drawCursor()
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
        let frame = frame(row: row, column: cells.startIndex, width: cells.count)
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

    private func drawCursor() {
        guard screen.isCursorVisible else { return }
        let cell = screen.rows[screen.cursor.row][screen.cursor.column]
        let isWide = screen.cursor.column + 1 < screen.size.columns
            && screen.rows[screen.cursor.row][screen.cursor.column + 1].isCovered
        let frame = frame(row: screen.cursor.row, column: screen.cursor.column, width: isWide ? 2 : 1)
        BeaconColor.accent.dynamicNSColor.set()
        guard window?.firstResponder === self else {
            frame.insetBy(dx: 0.5, dy: 0.5).frame()
            return
        }
        frame.fill()
        String(cell.character)
            .draw(at: frame.origin, withAttributes: attributes(of: cell.style, color: BeaconColor.canvas.dynamicNSColor))
    }

    private func frame(row: Int, column: Int, width: Int) -> NSRect {
        let cell = TerminalMetrics.cellSize
        return NSRect(
            x: TerminalMetrics.inset + CGFloat(column) * cell.width,
            y: TerminalMetrics.inset / 2 + CGFloat(row) * cell.height,
            width: CGFloat(width) * cell.width,
            height: cell.height
        )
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

private extension TerminalScreen.Color {
    /// Black, red, green, yellow, blue, magenta, cyan, and white, and then their bright variants.
    static let themeColors = [
        BeaconColor(light: 0x22252B, dark: 0x3B414D), .error, .green, .sand,
        .accent, BeaconColor(light: 0x8A3FA0, dark: 0xB477CF), BeaconColor(light: 0x24788A, dark: 0x6EB4BF),
        BeaconColor(light: 0xB8BCC4, dark: 0xDCE0E5),
        .muted, BeaconColor(light: 0xC9453A, dark: 0xF09A92), BeaconColor(light: 0x4C8F3F, dark: 0xB4D494), .clay,
        BeaconColor(light: 0x4C72E0, dark: 0x8FC0F2), BeaconColor(light: 0x9E50B5, dark: 0xC990E2),
        BeaconColor(light: 0x2E8C9F, dark: 0x87CBD6), BeaconColor(light: 0xD0D3D9, dark: 0xFFFFFF)
    ].map(\.dynamicNSColor)

    var nsColor: NSColor {
        switch self {
        case .rgb(let value):
            return Self.nsColor(red: value >> 16 & 0xFF, green: value >> 8 & 0xFF, blue: value & 0xFF)
        case .indexed(let index) where index < 16:
            return Self.themeColors[Int(index)]
        case .indexed(let index) where index < 232:
            let index = UInt32(index) - 16
            let parts = [index / 36, index / 6 % 6, index % 6].map { $0 == 0 ? 0 : 55 + $0 * 40 }
            return Self.nsColor(red: parts[0], green: parts[1], blue: parts[2])
        case .indexed(let index):
            let gray = 8 + (UInt32(index) - 232) * 10
            return Self.nsColor(red: gray, green: gray, blue: gray)
        }
    }

    private static func nsColor(red: UInt32, green: UInt32, blue: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }
}
