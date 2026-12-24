import AppKit
import SwiftUI

/// Every key the launcher handles besides typing in the search field.
struct LauncherKeyCommands: ViewModifier {
    let model: LauncherModel

    func body(content: Content) -> some View {
        content
            .onExitCommand { model.goBack() }
            .onKeyPress(.delete, phases: [.down, .repeat], action: delete)
            .onKeyPress(.upArrow, phases: [.down, .repeat]) { move(by: -1, $0) }
            .onKeyPress(.downArrow, phases: [.down, .repeat]) { move(by: 1, $0) }
            .onKeyPress(.leftArrow, phases: [.down, .repeat]) { moveToButton(by: -1, $0) }
            .onKeyPress(.rightArrow, phases: [.down, .repeat]) { moveToButton(by: 1, $0) }
            .onKeyPress(.return, phases: [.down, .repeat], action: run)
            .onKeyPress("k", phases: .down, action: toggleFavorite)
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
        model.goBack()
        return .handled
    }

    /// The arrows move the selection, and with ⌥ they reorder favorites.
    private func move(by offset: Int, _ keyPress: KeyPress) -> KeyPress.Result {
        if keyPress.modifiers.contains(.option), model.canReorderFavoriteForSelection {
            model.moveFavoriteForSelection(by: offset)
        } else {
            model.moveSelection(by: offset)
        }
        return .handled
    }

    /// → goes from the end of the query to the buttons of the selected extension, and ← goes back.
    private func moveToButton(by offset: Int, _ keyPress: KeyPress) -> KeyPress.Result {
        guard keyPress.modifiers.isDisjoint(with: [.command, .option, .shift, .control]),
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
        guard model.isSettingsButtonSelected || model.selectedExtensionButton != nil || model.isQueryBlank else {
            return .ignored
        }
        model.runSelected()
        return .handled
    }

    private func toggleFavorite(_ keyPress: KeyPress) -> KeyPress.Result {
        guard keyPress.modifiers.contains(.command) else { return .ignored }
        return model.toggleFavoriteForSelection() ? .handled : .ignored
    }
}
