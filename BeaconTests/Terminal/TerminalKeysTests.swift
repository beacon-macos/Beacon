import AppKit
import Testing
@testable import Beacon

@MainActor
struct TerminalKeysTests {
    private func input(
        _ characters: String, ignoringModifiers: String? = nil, _ modifiers: NSEvent.ModifierFlags = [],
        application: Bool = false
    ) throws -> String? {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: ignoringModifiers ?? characters,
            isARepeat: false, keyCode: 0
        ))
        return TerminalKeys.input(for: event, usesApplicationCursorKeys: application)
    }

    @Test func keysBecomeWhatTerminalsSend() throws {
        #expect(try input("a") == "a")
        #expect(try input("ї") == "ї")
        #expect(try input("\u{1B}") == "\u{1B}")
        #expect(try input("\r") == "\r")
        #expect(try input("\u{7F}") == "\u{7F}")
        #expect(try input("\u{F700}") == "\u{1B}[A")
        #expect(try input("\u{F700}", application: true) == "\u{1B}OA")
        #expect(try input("\u{F703}", .shift) == "\u{1B}[1;2C")
        #expect(try input("\u{F702}", .option) == "\u{1B}b")
        #expect(try input("\u{F72D}") == "\u{1B}[6~")
        #expect(try input("\u{F704}") == "\u{1B}OP")
        #expect(try input("\u{F739}") == nil)
        // The keypad's Enter has the same character as ⌃C.
        #expect(try input("\u{3}", ignoringModifiers: "c", .control) == "\u{3}")
        #expect(try input("\u{3}", ignoringModifiers: "с", .control) == "\u{3}")
        #expect(try input("\u{3}") == "\r")
    }

    @Test func pastedTextCannotPressKeys() {
        #expect(TerminalKeys.input(forPasted: "a\nb\r\n", isBracketed: false) == "a\rb\r")
        #expect(TerminalKeys.input(forPasted: "a\u{1B}[201~b", isBracketed: true) == "\u{1B}[200~a[201~b\u{1B}[201~")
    }
}
