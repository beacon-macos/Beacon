import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The terminal page: the screen of the shell, which gets nearly every key.
struct TerminalView: View {
    let session: TerminalSession
    let model: LauncherModel

    var body: some View {
        TerminalScreenView(screen: session.screen, onInput: session.send, onLauncherKey: performLauncherKey)
    }

    /// The launcher keeps ⌘K and the keys for the options it shows. Escape goes back while the shell waits for a
    /// command, and belongs to the program while one runs. ⌃[ always sends Escape, for shells with vi keys.
    private func performLauncherKey(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            guard event.characters == "k" else { return false }
            model.toggleOptions()
            return true
        }
        let isEscape = event.keyCode == UInt16(kVK_Escape)
        guard model.optionsMenu != nil else {
            guard isEscape, !session.isRunningProgram else { return false }
            model.goBack()
            return true
        }
        switch event.specialKey {
        case .upArrow: model.moveSelection(by: -1)
        case .downArrow: model.moveSelection(by: 1)
        case .carriageReturn, .enter: if !event.isARepeat { model.runSelected() }
        default: if isEscape { model.closeOptions() }
        }
        return true
    }
}
