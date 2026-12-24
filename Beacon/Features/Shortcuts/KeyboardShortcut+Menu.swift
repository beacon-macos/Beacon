import AppKit
import Carbon.HIToolbox
import SwiftUI

extension KeyboardShortcut {
    /// The shortcut as a menu item shows it, or `nil` when a menu cannot, as with a double tap.
    var menuShortcut: SwiftUI.KeyboardShortcut? {
        guard kind == .keyCombination, let key = keyEquivalent else { return nil }
        // Without `.custom`, SwiftUI may show a different key on some keyboard layouts.
        return SwiftUI.KeyboardShortcut(key, modifiers: eventModifiers, localization: .custom)
    }

    private var eventModifiers: SwiftUI.EventModifiers {
        var result: SwiftUI.EventModifiers = []
        if modifiers & UInt32(controlKey) != 0 { result.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { result.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { result.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { result.insert(.command) }
        return result
    }

    private var keyEquivalent: KeyEquivalent? {
        switch Int(keyCode) {
        case kVK_Space: .space
        case kVK_Return: .return
        case kVK_Tab: .tab
        case kVK_Delete: .delete
        case kVK_ForwardDelete: .deleteForward
        case kVK_Escape: .escape
        case kVK_LeftArrow: .leftArrow
        case kVK_RightArrow: .rightArrow
        case kVK_UpArrow: .upArrow
        case kVK_DownArrow: .downArrow
        case kVK_F1: Self.functionKey(NSF1FunctionKey)
        case kVK_F2: Self.functionKey(NSF2FunctionKey)
        case kVK_F3: Self.functionKey(NSF3FunctionKey)
        case kVK_F4: Self.functionKey(NSF4FunctionKey)
        case kVK_F5: Self.functionKey(NSF5FunctionKey)
        case kVK_F6: Self.functionKey(NSF6FunctionKey)
        case kVK_F7: Self.functionKey(NSF7FunctionKey)
        case kVK_F8: Self.functionKey(NSF8FunctionKey)
        case kVK_F9: Self.functionKey(NSF9FunctionKey)
        case kVK_F10: Self.functionKey(NSF10FunctionKey)
        case kVK_F11: Self.functionKey(NSF11FunctionKey)
        case kVK_F12: Self.functionKey(NSF12FunctionKey)
        default: characterKey
        }
    }

    /// The key's character, in lowercase because a menu adds Shift to an uppercase one.
    private var characterKey: KeyEquivalent? {
        let name = Self.keyName(for: keyCode).lowercased()
        guard name.count == 1, let character = name.first else { return nil }
        return KeyEquivalent(character)
    }

    private static func functionKey(_ code: Int) -> KeyEquivalent? {
        UnicodeScalar(code).map { KeyEquivalent(Character($0)) }
    }
}
