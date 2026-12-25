import AppKit

extension SettingsModel {
    /// Space and Tab stay with macOS, whose keyboard navigation uses them to reach and press controls.
    func handleKeyDown(_ event: NSEvent, isEditingText: Bool = false) -> Bool {
        // The arrows move the insertion point.
        if isEditingText, [Key.leftArrow, Key.rightArrow].contains(event.keyCode) { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch modifiers {
        case []: return handleKey(event.keyCode, isRepeat: event.isARepeat)
        case .command: return openTab(withDigitKey: event.keyCode)
        case .control where event.keyCode == Key.tab: moveTab(by: 1)
        case [.control, .shift] where event.keyCode == Key.tab: moveTab(by: -1)
        default: return false
        }
        return true
    }

    private func handleKey(_ keyCode: UInt16, isRepeat: Bool) -> Bool {
        switch keyCode {
        case Key.upArrow: moveSelection(by: -1)
        case Key.downArrow: moveSelection(by: 1)
        case Key.leftArrow: moveHorizontally(by: -1)
        case Key.rightArrow: moveHorizontally(by: 1)
        case Key.return, Key.enter:
            // Holding Return must not switch a setting back and forth.
            if !isRepeat { activateSelectedControl() }
        default: return false
        }
        return true
    }

    /// ← and → leave the switches alone, because turning the clipboard history off deletes it.
    private func moveHorizontally(by offset: Int) {
        switch selectedControl {
        case nil: moveTab(by: offset)
        case .theme: moveTheme(by: offset)
        case .liveCommandTrigger: moveLiveCommandTrigger(by: offset)
        default: break
        }
    }

    private func openTab(withDigitKey keyCode: UInt16) -> Bool {
        guard let index = Key.digits.firstIndex(of: keyCode),
              SettingsTab.allCases.indices.contains(index) else { return false }
        open(SettingsTab.allCases[index])
        return true
    }

    /// Key codes work the same in every keyboard layout.
    private enum Key {
        static let `return`: UInt16 = 36
        static let enter: UInt16 = 76
        static let tab: UInt16 = 48
        static let leftArrow: UInt16 = 123
        static let rightArrow: UInt16 = 124
        static let downArrow: UInt16 = 125
        static let upArrow: UInt16 = 126
        /// The keys from 1 to 9.
        static let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
    }
}
