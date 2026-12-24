import AppKit
import Testing
@testable import Beacon

@MainActor
struct TerminalScreenViewTests {
    private let view: TerminalScreenNSView
    private let window: NSWindow

    init() {
        var screen = TerminalScreen(size: TerminalSize(columns: 20, rows: 3))
        screen.append(Data((1...9).map { "line \($0)\r\n" }.joined().utf8))
        screen.append(Data("open /tmp/some-file.txt".utf8))
        view = TerminalScreenNSView(screen: screen)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 80), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.pasteboard = NSPasteboard(name: .init("BeaconTests-\(UUID().uuidString)"))
    }

    private func press(
        _ characters: String, ignoringModifiers: String? = nil, keyCode: UInt16 = 0,
        _ modifiers: NSEvent.ModifierFlags = [], isRepeated: Bool = false
    ) throws {
        view.keyDown(with: try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: ignoringModifiers ?? characters, isARepeat: isRepeated,
            keyCode: keyCode
        )))
    }

    private func mouse(_ type: NSEvent.EventType, row: CGFloat, column: CGFloat, clicks: Int = 1) throws -> NSEvent {
        let cell = TerminalMetrics.cellSize
        let point = NSPoint(
            x: TerminalMetrics.inset + column * cell.width, y: TerminalMetrics.inset / 2 + (row + 0.5) * cell.height
        )
        return try #require(NSEvent.mouseEvent(
            with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        ))
    }

    /// What ⌘C copies. The pasteboard of the person stays as it is.
    private func copiedText() -> String? {
        view.pasteboard.clearContents()
        view.copy(nil)
        return view.pasteboard.string(forType: .string)
    }

    @Test func keysAndComposedTextAreSent() throws {
        var input: [String] = []
        view.onInput = { input.append($0) }
        try press("\t", keyCode: 48)
        try press("\u{3}", ignoringModifiers: "c", keyCode: 8, .control)
        try press("j", keyCode: 38, isRepeated: true)
        try press("\r", keyCode: 36)
        #expect(input == ["\t", "\u{3}", "j", "\r"])

        input = []
        view.setMarkedText("´", selectedRange: NSRange(), replacementRange: NSRange())
        #expect(view.hasMarkedText())
        #expect(input.isEmpty)
        view.insertText("é", replacementRange: NSRange())
        #expect(!view.hasMarkedText())
        #expect(input == ["é"])
    }

    @Test func launcherKeysAreNotSent() throws {
        var input: [String] = []
        view.onInput = { input.append($0) }
        view.onLauncherKey = { $0.keyCode == 53 }
        try press("\u{1B}", keyCode: 53)
        #expect(input.isEmpty)
        try press("\u{1B}", ignoringModifiers: "[", keyCode: 33, .control)
        #expect(input == ["\u{1B}"])
    }

    @Test func selectedTextIsCopied() throws {
        #expect(copiedText() == nil)
        view.mouseDown(with: try mouse(.leftMouseDown, row: 0, column: 5))
        view.mouseDragged(with: try mouse(.leftMouseDragged, row: 1, column: 4))
        #expect(copiedText() == "9\nopen")
        view.mouseDragged(with: try mouse(.leftMouseDragged, row: 0, column: 0))
        #expect(copiedText() == "line")

        // The path is broken into two lines only because it is too long.
        view.mouseDown(with: try mouse(.leftMouseDown, row: 1, column: 3))
        view.mouseDragged(with: try mouse(.leftMouseDragged, row: 2, column: 20))
        #expect(copiedText() == "n /tmp/some-file.txt")

        view.mouseDown(with: try mouse(.leftMouseDown, row: 0, column: 1, clicks: 2))
        #expect(copiedText() == "line")
        view.mouseDown(with: try mouse(.leftMouseDown, row: 0, column: 1, clicks: 3))
        #expect(copiedText() == "line 9")

        view.selectAll(nil)
        #expect(copiedText()?.hasPrefix("line 1\nline 2\n") == true)
        try press("\r", keyCode: 36)
        #expect(copiedText() == nil)
    }

    @Test func olderLinesStayInPlaceWhileNewOnesArrive() throws {
        func topLine() throws -> String? {
            view.mouseDown(with: try mouse(.leftMouseDown, row: 0, column: 1, clicks: 3))
            return copiedText()
        }
        #expect(try topLine() == "line 9")
        try press("\u{F72C}", keyCode: 116, .shift)
        #expect(try topLine() == "line 7")

        var screen = TerminalScreen(size: TerminalSize(columns: 20, rows: 3))
        screen.append(Data((1...30).map { "line \($0)\r\n" }.joined().utf8))
        view.show(screen)
        #expect(try topLine() == "line 7")

        // Typing returns to the newest lines.
        try press("\r", keyCode: 36)
        #expect(try topLine() == "line 29")
    }

    @Test func pastedTextIsSent() {
        var input: [String] = []
        view.onInput = { input.append($0) }
        view.pasteboard.clearContents()
        view.pasteboard.setString("git status\n", forType: .string)
        view.paste(nil)
        #expect(input == ["git status\r"])
    }
}
