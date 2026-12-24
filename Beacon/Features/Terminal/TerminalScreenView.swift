import AppKit
import SwiftUI

/// The terminal's screen, which gets every key that is typed.
struct TerminalScreenView: NSViewRepresentable {
    let screen: TerminalScreen
    let onInput: (String) -> Void
    /// Handles keys that belong to the launcher, such as ⌘K, and returns whether it used the key.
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
    static let font = font(weight: .regular)
    static let boldFont = font(weight: .bold)
    static let cellSize = CGSize(
        width: ("0" as NSString).size(withAttributes: [.font: font]).width,
        height: ceil(font.ascender - font.descender + font.leading)
    )

    static let screenSize = TerminalSize(
        columns: Int((pageSize.width - 2 * inset) / cellSize.width),
        rows: Int((pageSize.height - inset) / cellSize.height)
    )

    /// Prompts such as Powerlevel10k use symbols that only Nerd Fonts have, so an installed one provides them.
    private static let symbolFontFamily: String? = {
        let families = NSFontManager.shared.availableFontFamilies
        return families.first { $0 == "Symbols Nerd Font Mono" } ?? families.first { $0.hasSuffix("Nerd Font Mono") }
    }()

    private static func font(weight: NSFont.Weight) -> NSFont {
        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: weight)
        guard let symbolFontFamily else { return font }
        let symbols = NSFontDescriptor(fontAttributes: [.family: symbolFontFamily])
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.cascadeList: [symbols]]), size: 12) ?? font
    }
}

/// Draws the viewport and turns events into input for the program or changes of the viewport.
final class TerminalScreenNSView: NSView {
    var onInput: ((String) -> Void)?
    var onLauncherKey: ((NSEvent) -> Bool)?
    var pasteboard = NSPasteboard.general
    private var viewport: TerminalViewport {
        didSet { needsDisplay = true }
    }
    private var scrollDistance: CGFloat = 0
    /// Typed text that still waits for further keys, such as an accent for its letter.
    private var markedText = ""

    init(screen: TerminalScreen) {
        viewport = TerminalViewport(screen: screen)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.textArea)
        setAccessibilityLabel("Terminal screen")
        setAccessibilityIdentifier("terminalScreen")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var screen: TerminalScreen {
        viewport.screen
    }

    func show(_ screen: TerminalScreen) {
        viewport.update(to: screen)
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        // The search field may take the keyboard back while it leaves the window.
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
        if markedText.isEmpty {
            if onLauncherKey?(event) == true || scrolls(with: event) { return }
            guard !event.modifierFlags.contains(.command) else {
                super.keyDown(with: event)
                return
            }
            // Repeated keys skip the text input too, because macOS would offer accents for a held one.
            guard event.isText, !event.isARepeat else {
                let input = TerminalKeys.input(for: event, usesApplicationCursorKeys: screen.usesApplicationCursorKeys)
                if let input {
                    send(input)
                }
                return
            }
        }
        interpretKeyEvents([event])
    }

    private func send(_ input: String) {
        viewport.reset()
        onInput?(input)
    }

    /// ⌘. and other ways to cancel arrive here instead of `keyDown`.
    override func cancelOperation(_ sender: Any?) {
        send("\u{1B}")
    }

    /// Keys that the text input has no text for arrive here, and would make a sound otherwise.
    override func doCommand(by selector: Selector) {}

    @objc func paste(_ sender: Any?) {
        guard let text = pasteboard.string(forType: .string) else { return }
        send(TerminalKeys.input(forPasted: text, isBracketed: screen.bracketsPastedText))
    }

    // MARK: - Scrolling

    /// ⇧ with Page Up or Page Down scrolls here, because the shell gets these keys without it.
    private func scrolls(with event: NSEvent) -> Bool {
        guard !screen.isAlternate, event.modifierFlags.contains(.shift) else { return false }
        switch event.specialKey {
        case .pageUp: viewport.scroll(by: 1 - screen.size.rows)
        case .pageDown: viewport.scroll(by: screen.size.rows - 1)
        default: return false
        }
        return true
    }

    /// Programs with a screen of their own scroll with the arrow keys.
    override func scrollWheel(with event: NSEvent) {
        scrollDistance += event.hasPreciseScrollingDeltas
            ? event.scrollingDeltaY
            : event.scrollingDeltaY * TerminalMetrics.cellSize.height
        let lineCount = Int(scrollDistance / TerminalMetrics.cellSize.height)
        guard lineCount != 0 else { return }
        scrollDistance -= CGFloat(lineCount) * TerminalMetrics.cellSize.height
        guard screen.isAlternate else {
            viewport.scroll(by: -lineCount)
            return
        }
        let key = (screen.usesApplicationCursorKeys ? "\u{1B}O" : "\u{1B}[") + (lineCount > 0 ? "A" : "B")
        send(String(repeating: key, count: abs(lineCount)))
    }

    // MARK: - Selection

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        switch event.clickCount {
        case 1: viewport.startSelection(at: position(of: event, rounding: .toNearestOrAwayFromZero))
        case 2: viewport.selectWord(at: position(of: event, rounding: .down))
        default: viewport.selectLine(at: position(of: event, rounding: .down))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let y = convert(event.locationInWindow, from: nil).y
        if y < 0 || y > bounds.height {
            viewport.scroll(by: y < 0 ? -1 : 1)
        }
        viewport.extendSelection(to: position(of: event, rounding: .toNearestOrAwayFromZero))
    }

    @objc func copy(_ sender: Any?) {
        guard let text = viewport.selectedText else { return }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    override func selectAll(_ sender: Any?) {
        viewport.selectAll()
    }

    /// Rounding down finds the cell under the pointer, and rounding to the nearest finds the gap between two cells.
    private func position(of event: NSEvent, rounding rule: FloatingPointRoundingRule) -> TerminalScreen.Position {
        let point = convert(event.locationInWindow, from: nil)
        let cell = TerminalMetrics.cellSize
        return viewport.position(
            row: Int(((point.y - TerminalMetrics.inset / 2) / cell.height).rounded(.down)),
            column: Int(((point.x - TerminalMetrics.inset) / cell.width).rounded(rule))
        )
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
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
            frame(row: row, column: columns.lowerBound, width: columns.count).fill(using: .sourceOver)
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
        guard markedText.isEmpty else {
            BeaconColor.canvas.dynamicNSColor.setFill()
            let attributes = attributes(of: .init(isUnderlined: true), color: BeaconColor.ink.dynamicNSColor)
            NSRect(origin: frame.origin, size: markedText.size(withAttributes: attributes)).fill()
            markedText.draw(at: frame.origin, withAttributes: attributes)
            return
        }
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

// MARK: - Text input

/// Lets macOS compose text from several keys, such as accents and Chinese characters, and insert emoji.
extension TerminalScreenNSView: NSTextInputClient {
    func insertText(_ string: Any, replacementRange: NSRange) {
        markedText = ""
        let text = Self.text(from: string)
        guard !text.isEmpty else { return }
        send(text)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        markedText = Self.text(from: string)
        needsDisplay = true
    }

    func unmarkText() {
        markedText = ""
        needsDisplay = true
    }

    func hasMarkedText() -> Bool {
        !markedText.isEmpty
    }

    func markedRange() -> NSRange {
        markedText.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: markedText.utf16.count)
    }

    func selectedRange() -> NSRange {
        NSRange(location: markedText.utf16.count, length: 0)
    }

    func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        []
    }

    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        nil
    }

    func characterIndex(for point: NSPoint) -> Int {
        NSNotFound
    }

    /// Where macOS shows its list of characters.
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        let frame = frame(row: screen.cursor.row, column: screen.cursor.column, width: 1)
        return window?.convertToScreen(convert(frame, to: nil)) ?? .zero
    }

    private static func text(from string: Any) -> String {
        (string as? NSAttributedString)?.string ?? string as? String ?? ""
    }
}

private extension NSEvent {
    /// Whether the key types text, possibly together with the next one, and is not a control key.
    var isText: Bool {
        guard specialKey == nil, !modifierFlags.contains(.control) else { return false }
        return characters?.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F } ?? false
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
