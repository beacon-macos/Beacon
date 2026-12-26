import AppKit

extension NSEvent {
    /// Leaves out flags that are not held keys, such as the ones that macOS sets for the arrow keys.
    var shortcutModifiers: ModifierFlags {
        modifierFlags.intersection([.command, .option, .control, .shift])
    }

    var isCommandW: Bool {
        shortcutModifiers == .command && charactersIgnoringModifiers == "w"
    }
}
