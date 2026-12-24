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

/// Turns events into input for the program, or into scrolling and selecting.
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

    override func draw(_ dirtyRect: NSRect) {
        TerminalRenderer(
            viewport: viewport,
            markedText: markedText,
            hasKeyboard: window?.firstResponder === self,
            bounds: bounds
        ).draw()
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
        send(String(ControlCharacter.escape))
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
        let frame = TerminalMetrics.frame(row: screen.cursor.row, column: screen.cursor.column, width: 1)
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
