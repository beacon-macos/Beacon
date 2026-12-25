import AppKit
import SwiftUI

struct LauncherKeyCommands: ViewModifier {
    let model: LauncherModel

    func body(content: Content) -> some View {
        content
            .onExitCommand { if !model.isShowingTerminal { model.goBack() } }
            .onKeyPress(.delete, phases: [.down, .repeat]) { handle($0, with: delete) }
            .onKeyPress(.upArrow, phases: [.down, .repeat]) { handle($0) { move(by: -1, $0) } }
            .onKeyPress(.downArrow, phases: [.down, .repeat]) { handle($0) { move(by: 1, $0) } }
            .onKeyPress(.leftArrow, phases: [.down, .repeat]) { handle($0) { moveToButton(by: -1, $0) } }
            .onKeyPress(.rightArrow, phases: [.down, .repeat]) { handle($0) { moveToButton(by: 1, $0) } }
            .onKeyPress(.return, phases: [.down, .repeat]) { handle($0, with: run) }
            .onKeyPress(phases: .down) { handle($0, with: toggleOptions) }
    }

    private func handle(_ keyPress: KeyPress, with action: (KeyPress) -> KeyPress.Result) -> KeyPress.Result {
        model.isShowingTerminal ? .ignored : action(keyPress)
    }

    private func delete(_ keyPress: KeyPress) -> KeyPress.Result {
        if keyPress.modifiers.contains(.command), model.isShowingExtensions || model.isShowingClipboardHistory {
            if keyPress.phase == .down {
                model.deleteSelected()
            }
            return .handled
        }
        guard model.isShowingPage, model.query.isEmpty else { return .ignored }
        model.goBack()
        return .handled
    }

    private func move(by offset: Int, _ keyPress: KeyPress) -> KeyPress.Result {
        if model.isEditingLongText, model.optionsMenu == nil, !model.isSettingsButtonSelected, model.selectedIndex == 0,
           canMoveInsertionPoint(by: offset) {
            return .ignored
        }
        if keyPress.modifiers.contains(.option), model.optionsMenu == nil, model.canReorderFavoriteForSelection {
            model.moveFavoriteForSelection(by: offset)
        } else {
            // Holding ↑ stops at the first result.
            model.moveSelection(by: offset, wraps: keyPress.phase == .down)
        }
        return .handled
    }

    private func moveToButton(by offset: Int, _ keyPress: KeyPress) -> KeyPress.Result {
        guard model.optionsMenu == nil,
              keyPress.modifiers.isDisjoint(with: [.command, .option, .shift, .control]),
              model.selectedExtensionButton != nil || isInsertionPointAtEnd else { return .ignored }
        return model.moveExtensionButtonSelection(by: offset) ? .handled : .ignored
    }

    private var editor: NSTextView? {
        NSApp.keyWindow?.firstResponder as? NSTextView
    }

    /// Whether the text has another line above or below the insertion point.
    private func canMoveInsertionPoint(by offset: Int) -> Bool {
        guard let editor else { return false }
        let edge = offset < 0 ? 0 : editor.string.utf16.count
        return editor.lineOrigin(at: editor.selectedRange().location) != editor.lineOrigin(at: edge)
    }

    private var isInsertionPointAtEnd: Bool {
        guard let editor else { return true }
        return editor.selectedRange() == NSRange(location: editor.string.utf16.count, length: 0)
    }

    /// While a query is typed, the search field handles Return itself when it submits, which selects its text. That would
    /// get in the way of editing a longer text.
    private func run(_ keyPress: KeyPress) -> KeyPress.Result {
        // Holding Return must not confirm what the first press only asked about.
        guard keyPress.phase == .down else { return .handled }
        if model.isEditingLongText, model.optionsMenu == nil, let editor {
            // Return also confirms text that an input method is still composing.
            if editor.hasMarkedText() { return .ignored }
            if !keyPress.modifiers.isDisjoint(with: [.shift, .option]) {
                editor.insertNewlineIgnoringFieldEditor(nil)
                return .handled
            }
        }
        guard model.optionsMenu != nil || model.isSettingsButtonSelected || model.selectedExtensionButton != nil
                || model.isQueryBlank || model.isEditingLongText else {
            return .ignored
        }
        model.runSelected()
        return .handled
    }

    private func toggleOptions(_ keyPress: KeyPress) -> KeyPress.Result {
        // SwiftUI reports the letter without ⌘, which is not a Latin one in layouts such as Ukrainian.
        guard keyPress.modifiers.contains(.command),
              keyPress.key == "k" || NSApp.currentEvent?.characters == "k" else { return .ignored }
        model.toggleOptions()
        return .handled
    }
}

private extension NSTextView {
    func lineOrigin(at location: Int) -> CGFloat {
        firstRect(forCharacterRange: NSRange(location: location, length: 0), actualRange: nil).minY
    }
}
