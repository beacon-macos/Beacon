import Carbon.HIToolbox
import Foundation
import SwiftUI
import Testing
@testable import Beacon

struct ShortcutTests {
    @Test @MainActor func doubleModifierRequiresTwoQuickPresses() {
        var detector = DoubleModifierPressDetector()

        let firstPress = detector.flagsChanged(modifierIsPressed: true, hasOtherModifiers: false, timestamp: 1.0)
        let firstRelease = detector.flagsChanged(modifierIsPressed: false, hasOtherModifiers: false, timestamp: 1.1)
        let secondPress = detector.flagsChanged(modifierIsPressed: true, hasOtherModifiers: false, timestamp: 1.3)

        #expect(!firstPress)
        #expect(!firstRelease)
        #expect(secondPress)
    }

    @Test @MainActor func doubleModifierRejectsSlowOrModifiedPresses() {
        var detector = DoubleModifierPressDetector()

        let firstPress = detector.flagsChanged(modifierIsPressed: true, hasOtherModifiers: false, timestamp: 1.0)
        let firstRelease = detector.flagsChanged(modifierIsPressed: false, hasOtherModifiers: false, timestamp: 1.1)
        let slowPress = detector.flagsChanged(modifierIsPressed: true, hasOtherModifiers: false, timestamp: 1.5)
        let slowRelease = detector.flagsChanged(modifierIsPressed: false, hasOtherModifiers: false, timestamp: 1.6)
        let modifiedPress = detector.flagsChanged(modifierIsPressed: true, hasOtherModifiers: true, timestamp: 1.7)

        #expect(!firstPress)
        #expect(!firstRelease)
        #expect(!slowPress)
        #expect(!slowRelease)
        #expect(!modifiedPress)
    }

    @Test @MainActor func doubleModifierShortcutPersists() {
        let defaults = isolatedDefaults(named: #function)
        ShortcutSettings(defaults: defaults).shortcut = .doubleTap(.command)

        let restored = ShortcutSettings(defaults: defaults)
        #expect(restored.shortcut == .doubleTap(.command))
        #expect(restored.shortcut.keyCapComponents == ["⌘", "⌘"])
    }

    @Test func modifiersAreShownInTheOrderOfMacOS() {
        let shortcut = Beacon.KeyboardShortcut(
            keyCode: UInt32(kVK_F5),
            modifiers: UInt32(cmdKey | shiftKey | optionKey | controlKey)
        )
        #expect(shortcut.keyCapComponents == ["⌃", "⌥", "⇧", "⌘", "F5"])
    }

    @Test func menuShowsTheChosenKeyCombination() {
        let optionSpace = Beacon.KeyboardShortcut.default.menuShortcut
        #expect(optionSpace?.key == .space)
        #expect(optionSpace?.modifiers == .option)

        let functionKey = Beacon.KeyboardShortcut(
            keyCode: UInt32(kVK_F5),
            modifiers: UInt32(controlKey | shiftKey | cmdKey)
        ).menuShortcut
        #expect(functionKey?.key.character == "\u{F708}")
        #expect(functionKey?.modifiers == [.control, .shift, .command])
    }

    @Test(arguments: Beacon.KeyboardShortcut.Modifier.allCases)
    func menuHasNoKeyEquivalentForDoubleTap(_ modifier: Beacon.KeyboardShortcut.Modifier) {
        #expect(Beacon.KeyboardShortcut.doubleTap(modifier).menuShortcut == nil)
    }
}
