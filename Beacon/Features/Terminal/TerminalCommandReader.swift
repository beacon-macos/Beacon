import Foundation

/// Finds out which command the person typed last, to suggest it when they save one.
///
/// Shells do not tell the terminal, so this remembers where the cursor was when the person began to type and reads
/// the command from the screen, which also has what completion and the history filled in. It can be wrong, for example
/// when a prompt changes its width, so the person must see the command before it is used.
nonisolated struct TerminalCommandReader {
    private enum State {
        /// The shell has not asked for a command yet, so the screen shows only later what is typed. The text is `nil`
        /// when keys were pressed whose effect only the shell knows.
        case starting(typed: String?)
        case prompt
        case typing(from: TerminalScreen.Position)
        /// Return was pressed, and the screen showed `text` then.
        case submitted(from: TerminalScreen.Position, text: String)
        /// It is not known where the command starts.
        case unknown
    }

    private var state = State.starting(typed: "")
    private var lastCommand = ""

    /// The command that is being typed, or else the last one that ran. Empty when neither is known.
    func command(on screen: TerminalScreen) -> String {
        let typed: String? = switch state {
        case .starting(let typed): typed
        case .typing(let start) where !screen.isAlternate: Self.text(from: start, on: screen)
        default: nil
        }
        return typed.flatMap { $0.isEmpty ? nil : $0 } ?? lastCommand
    }

    /// Call this only for input that the shell gets, and not for the input of programs.
    mutating func willSend(_ input: String, on screen: TerminalScreen) {
        switch state {
        case .starting(let typed):
            if typed == "", Self.hasPrompt(screen) {
                beginCommand(with: input, on: screen)
            } else {
                rememberTyping(input, after: typed)
            }
        case .prompt:
            beginCommand(with: input, on: screen)
        case .typing(let start), .submitted(let start, _):
            continueCommand(with: input, from: start, on: screen)
        case .unknown:
            if input.contains(where: { [ControlCharacter.returnKey, ControlCharacter.interrupt].contains($0) }) {
                state = .prompt
            }
        }
    }

    /// Shells may redraw the command when it is submitted, for example without a suggestion that was not accepted.
    mutating func screenDidChange(to screen: TerminalScreen) {
        guard case .submitted(let start, let text) = state else { return }
        let redrawnText = screen.isAlternate ? "" : Self.text(from: start, on: screen)
        // The cursor leaves the line of the command, unless the command cleared the screen.
        guard screen.cursorLinePosition.row != start.row || redrawnText.isEmpty else { return }
        // Something else may be in its place already, such as the screen of vim.
        let isSameCommand = text.hasPrefix(redrawnText) || redrawnText.hasPrefix(text)
        let command = isSameCommand && !redrawnText.isEmpty ? redrawnText : text
        if !command.isEmpty { lastCommand = command }
        state = .prompt
    }

    /// Follows the keys themselves, because the screen does not show the command yet.
    private mutating func rememberTyping(_ input: String, after typed: String?) {
        var typed = typed
        for character in input {
            switch character {
            case ControlCharacter.returnKey:
                if let typed, !typed.isEmpty { lastCommand = typed }
                state = .prompt
                return
            case ControlCharacter.delete: typed = typed.map { String($0.dropLast()) }
            case ControlCharacter.clearLine, ControlCharacter.interrupt: typed = ""
            case _ where character.unicodeScalars.contains { $0.value < 0x20 }: typed = nil
            default: typed?.append(character)
            }
        }
        state = .starting(typed: typed)
    }

    private mutating func beginCommand(with input: String, on screen: TerminalScreen) {
        // These leave an empty command line behind.
        let keysForEmptyLine = [
            ControlCharacter.returnKey, ControlCharacter.interrupt, ControlCharacter.endOfInput,
            ControlCharacter.clearScreen
        ]
        if keysForEmptyLine.map(String.init).contains(input) { return }
        guard Self.hasPrompt(screen) else {
            state = input.contains(ControlCharacter.returnKey) ? .prompt : .unknown
            return
        }
        continueCommand(with: input, from: screen.cursorLinePosition, on: screen)
    }

    private mutating func continueCommand(
        with input: String, from start: TerminalScreen.Position, on screen: TerminalScreen
    ) {
        if input.contains(ControlCharacter.returnKey) {
            state = .submitted(from: start, text: Self.text(from: start, on: screen))
        } else if input.contains(ControlCharacter.interrupt) {
            state = .prompt
        } else if input.contains(ControlCharacter.clearScreen) {
            state = .unknown
        } else {
            state = .typing(from: start)
        }
    }

    /// Whether there is something in front of the cursor.
    private static func hasPrompt(_ screen: TerminalScreen) -> Bool {
        !screen.isAlternate && screen.rows[screen.cursor.row][..<screen.cursor.column].contains { $0.character != " " }
    }

    /// The command that starts at a position, with the lines it goes on in.
    private static func text(from start: TerminalScreen.Position, on screen: TerminalScreen) -> String {
        var end = TerminalScreen.Position(row: start.row, column: screen.size.columns)
        while screen.cells(ofLine: end.row).last?.isWrapped == true { end.row += 1 }
        var text = screen.text(from: start, to: end)
        // Some shells show a second prompt at the right edge, with a wide gap in front of it.
        let hasRightPrompt = screen.cells(ofLine: end.row).suffix(2).contains { $0.character != " " }
        if hasRightPrompt, end.row == start.row, let gap = text.range(of: "   ", options: .backwards) {
            text = String(text[..<gap.lowerBound])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
