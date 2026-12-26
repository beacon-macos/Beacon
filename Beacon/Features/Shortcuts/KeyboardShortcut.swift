import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation

struct KeyboardShortcut: Equatable, Sendable {
    enum Kind: Int, Sendable {
        case keyCombination
        case doubleOption
        case doubleCommand
        case doubleControl
        case doubleShift
    }

    /// In the order in which macOS writes them.
    enum Modifier: CaseIterable, Hashable, Sendable {
        case control
        case option
        case shift
        case command

        var glyph: String {
            switch self {
            case .control: "⌃"
            case .option: "⌥"
            case .shift: "⇧"
            case .command: "⌘"
            }
        }

        var carbonFlag: UInt32 {
            switch self {
            case .control: UInt32(controlKey)
            case .option: UInt32(optionKey)
            case .shift: UInt32(shiftKey)
            case .command: UInt32(cmdKey)
            }
        }

        var eventFlag: NSEvent.ModifierFlags {
            switch self {
            case .control: .control
            case .option: .option
            case .shift: .shift
            case .command: .command
            }
        }

        var cgEventFlag: CGEventFlags {
            switch self {
            case .control: .maskControl
            case .option: .maskAlternate
            case .shift: .maskShift
            case .command: .maskCommand
            }
        }
    }

    var kind: Kind
    var keyCode: UInt32
    var modifiers: UInt32

    static let `default` = KeyboardShortcut(
        keyCode: UInt32(kVK_Space),
        modifiers: UInt32(optionKey)
    )

    var doubleTapModifier: Modifier? {
        switch kind {
        case .keyCombination: nil
        case .doubleOption: .option
        case .doubleCommand: .command
        case .doubleControl: .control
        case .doubleShift: .shift
        }
    }

    var keyCapComponents: [String] {
        if let doubleTapModifier {
            return [doubleTapModifier.glyph, doubleTapModifier.glyph]
        }
        return Modifier.allCases.filter(contains).map(\.glyph) + [Self.keyName(for: keyCode)]
    }

    var displayName: String {
        keyCapComponents.joined()
    }

    init(keyCode: UInt32, modifiers: UInt32) {
        kind = .keyCombination
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(kind: Kind, keyCode: UInt32, modifiers: UInt32) {
        self.kind = kind
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(event: NSEvent) {
        kind = .keyCombination
        keyCode = UInt32(event.keyCode)
        modifiers = Self.carbonModifiers(from: event.modifierFlags)
    }

    static func doubleTap(_ modifier: Modifier) -> KeyboardShortcut {
        switch modifier {
        case .option:
            KeyboardShortcut(kind: .doubleOption, keyCode: UInt32(kVK_Option), modifiers: UInt32(optionKey))
        case .command:
            KeyboardShortcut(kind: .doubleCommand, keyCode: UInt32(kVK_Command), modifiers: UInt32(cmdKey))
        case .control:
            KeyboardShortcut(kind: .doubleControl, keyCode: UInt32(kVK_Control), modifiers: UInt32(controlKey))
        case .shift:
            KeyboardShortcut(kind: .doubleShift, keyCode: UInt32(kVK_Shift), modifiers: UInt32(shiftKey))
        }
    }

    func contains(_ modifier: Modifier) -> Bool {
        modifiers & modifier.carbonFlag != 0
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        Modifier.allCases
            .filter { flags.contains($0.eventFlag) }
            .reduce(0) { $0 | $1.carbonFlag }
    }
}

// MARK: - Key names

extension KeyboardShortcut {
    private static let namedKeys: [UInt32: String] = [
        UInt32(kVK_Space): "Space",
        UInt32(kVK_Return): "↩",
        UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Delete): "⌫",
        UInt32(kVK_ForwardDelete): "⌦",
        UInt32(kVK_Escape): "Esc",
        UInt32(kVK_LeftArrow): "←",
        UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑",
        UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2",
        UInt32(kVK_F3): "F3", UInt32(kVK_F4): "F4",
        UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
        UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8",
        UInt32(kVK_F9): "F9", UInt32(kVK_F10): "F10",
        UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12"
    ]

    static func keyName(for keyCode: UInt32) -> String {
        namedKeys[keyCode] ?? characterInCurrentLayout(for: keyCode) ?? "Key \(keyCode)"
    }

    private static func characterInCurrentLayout(for keyCode: UInt32) -> String? {
        let source = TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
        guard let rawData = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData),
              let layoutPointer = CFDataGetBytePtr(unsafeBitCast(rawData, to: CFData.self)) else { return nil }

        let keyboardLayout = UnsafeRawPointer(layoutPointer).assumingMemoryBound(to: UCKeyboardLayout.self)
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(
            keyboardLayout,
            UInt16(keyCode),
            UInt16(kUCKeyActionDisplay),
            0,
            UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            characters.count,
            &length,
            &characters
        )
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}
