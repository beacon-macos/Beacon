import Foundation

/// The commands that ran before, oldest first, and the one the arrows have reached.
@MainActor
final class TerminalHistory {
    static let maximumCount = 100
    static let key = "terminalCommandHistory"

    private(set) var commands: [String] {
        didSet { defaults.set(commands, forKey: Self.key) }
    }
    /// The position in `commands`, or `nil` at the command that is being typed.
    private var position: Int?
    private var draft = ""
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        commands = defaults.stringArray(forKey: Self.key) ?? []
    }

    /// As in a shell, a command that starts with a space is not saved, so a secret in it stays out of the history.
    func record(_ command: String) {
        leave()
        guard command.first?.isWhitespace == false, command != commands.last else { return }
        commands = (commands + [command]).suffix(Self.maximumCount)
    }

    /// Moves to an older command with -1 or a newer one with 1. Past the newest is `currentText` as it was typed.
    /// Returns `nil` when there is nothing further in that direction.
    func move(by offset: Int, from currentText: String) -> String? {
        let nextPosition = (position ?? commands.count) + offset
        guard nextPosition >= 0, nextPosition <= commands.count, nextPosition != position ?? commands.count else {
            return nil
        }
        if position == nil {
            draft = currentText
        }
        position = nextPosition == commands.count ? nil : nextPosition
        return position.map { commands[$0] } ?? draft
    }

    /// Makes the arrows start at the newest command again.
    func leave() {
        position = nil
        draft = ""
    }

    func clear() {
        leave()
        commands = []
    }
}
