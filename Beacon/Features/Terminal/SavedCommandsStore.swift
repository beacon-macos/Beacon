import Foundation

/// The commands that the person saved to run them from the launcher.
@MainActor
final class SavedCommandsStore {
    static let key = "savedTerminalCommands"

    private(set) var commands: [String] {
        didSet { defaults.set(commands, forKey: Self.key) }
    }
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        // Results need unique identifiers, whatever is in the settings.
        commands = (defaults.stringArray(forKey: Self.key) ?? []).reduce(into: []) { commands, command in
            if !commands.contains(command) { commands.append(command) }
        }
    }

    /// Does nothing when the command is saved already.
    func add(_ command: String) {
        guard !commands.contains(command) else { return }
        commands.append(command)
    }

    func remove(_ command: String) {
        commands.removeAll { $0 == command }
    }
}
