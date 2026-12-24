import AppKit
import SwiftUI

/// Every key the launcher handles besides typing in the search field.
///
/// While a program such as vim fills the terminal page, all keys are for its screen.
struct LauncherKeyCommands: ViewModifier {
    let model: LauncherModel

    func body(content: Content) -> some View {
        content
            .onExitCommand { if !model.isTerminalInteractive { model.goBack() } }
            .onKeyPress(.delete, phases: [.down, .repeat]) { handle($0, with: delete) }
            .onKeyPress(.upArrow, phases: [.down, .repeat]) { handle($0) { move(by: -1, $0) } }
            .onKeyPress(.downArrow, phases: [.down, .repeat]) { handle($0) { move(by: 1, $0) } }
            .onKeyPress(.leftArrow, phases: [.down, .repeat]) { handle($0) { moveToButton(by: -1, $0) } }
            .onKeyPress(.rightArrow, phases: [.down, .repeat]) { handle($0) { moveToButton(by: 1, $0) } }
            .onKeyPress(.return, phases: [.down, .repeat]) { handle($0, with: run) }
            .onKeyPress(phases: .down) { handle($0, with: toggleOptions) }
            .onKeyPress(phases: .down) { handle($0, with: interrupt) }
    }

    private func handle(_ keyPress: KeyPress, with action: (KeyPress) -> KeyPress.Result) -> KeyPress.Result {
        model.isTerminalInteractive ? .ignored : action(keyPress)
    }

    /// ⌘⌫ deletes the selected item, and ⌫ in an empty search field leaves the page.
    private func delete(_ keyPress: KeyPress) -> KeyPress.Result {
        if keyPress.modifiers.contains(.command), model.isShowingExtensions || model.isShowingClipboardHistory {
            if keyPress.phase == .down {
                model.deleteSelected()
            }
            return .handled
        }
        guard model.isShowingPage, model.query.isEmpty else { return .ignored }
        // Holding ⌫ to erase a command must not leave the terminal.
        guard !model.isShowingTerminal || keyPress.phase == .down else { return .handled }
        model.goBack()
        return .handled
    }

    /// The arrows move the selection, and with ⌥ they reorder favorites unless the options are shown.
    private func move(by offset: Int, _ keyPress: KeyPress) -> KeyPress.Result {
        if keyPress.modifiers.contains(.option), model.optionsMenu == nil, model.canReorderFavoriteForSelection {
            model.moveFavoriteForSelection(by: offset)
        } else {
            model.moveSelection(by: offset)
        }
        return .handled
    }

    /// → goes from the end of the query to the buttons of the selected extension, and ← goes back.
    private func moveToButton(by offset: Int, _ keyPress: KeyPress) -> KeyPress.Result {
        guard model.optionsMenu == nil,
              keyPress.modifiers.isDisjoint(with: [.command, .option, .shift, .control]),
              model.selectedExtensionButton != nil || isInsertionPointAtEnd else { return .ignored }
        return model.moveExtensionButtonSelection(by: offset) ? .handled : .ignored
    }

    private var isInsertionPointAtEnd: Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return true }
        return editor.selectedRange() == NSRange(location: editor.string.utf16.count, length: 0)
    }

    /// While a query is typed, the search field handles Return itself when it submits.
    private func run(_ keyPress: KeyPress) -> KeyPress.Result {
        // Holding Return must not confirm what the first press only asked about.
        guard keyPress.phase == .down else { return .handled }
        guard model.optionsMenu != nil || model.isSettingsButtonSelected || model.selectedExtensionButton != nil
                || model.isQueryBlank else {
            return .ignored
        }
        model.runSelected()
        return .handled
    }

    /// ⌘K shows the options or closes them.
    private func toggleOptions(_ keyPress: KeyPress) -> KeyPress.Result {
        // SwiftUI reports the letter without ⌘, which is not a Latin one in layouts such as Ukrainian.
        guard keyPress.modifiers.contains(.command),
              keyPress.key == "k" || NSApp.currentEvent?.characters == "k" else { return .ignored }
        model.toggleOptions()
        return .handled
    }

    /// ⌃C stops the command that runs on the terminal page.
    private func interrupt(_ keyPress: KeyPress) -> KeyPress.Result {
        guard model.isShowingTerminal, keyPress.modifiers == .control,
              keyPress.key == "c" || NSApp.currentEvent?.characters == "\u{3}" else { return .ignored }
        model.interruptTerminal()
        return .handled
    }
}
