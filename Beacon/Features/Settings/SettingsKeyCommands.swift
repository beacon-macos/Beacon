import AppKit

extension SettingsModel {
    /// Space and Tab stay with macOS, whose keyboard navigation uses them to reach and press controls.
    func handleKeyDown(_ event: NSEvent, isEditingText: Bool = false) -> Bool {
        // The arrows move the insertion point.
        if isEditingText, [KeyCode.leftArrow, KeyCode.rightArrow].contains(event.keyCode) { return false }
        switch event.shortcutModifiers {
        case []: return handleKey(event.keyCode, isRepeat: event.isARepeat)
        case .command: return openTab(withDigitKey: event.keyCode)
        case .control where event.keyCode == KeyCode.tab: moveTab(by: 1)
        case [.control, .shift] where event.keyCode == KeyCode.tab: moveTab(by: -1)
        default: return false
        }
        return true
    }

    private func handleKey(_ keyCode: UInt16, isRepeat: Bool) -> Bool {
        switch keyCode {
        case KeyCode.upArrow: moveSelection(by: -1)
        case KeyCode.downArrow: moveSelection(by: 1)
        case KeyCode.leftArrow: moveHorizontally(by: -1)
        case KeyCode.rightArrow: moveHorizontally(by: 1)
        case KeyCode.return, KeyCode.keypadEnter:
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
        guard let index = KeyCode.digitsFromOneToNine.firstIndex(of: keyCode),
              SettingsTab.allCases.indices.contains(index) else { return false }
        open(SettingsTab.allCases[index])
        return true
    }
}
