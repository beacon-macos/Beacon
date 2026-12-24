import Foundation

extension LauncherResult {
    /// Opens the page that saves a command.
    static let newSavedCommand = LauncherResult(
        id: LauncherResultID.newSavedCommand,
        title: "Save Terminal Command",
        subtitle: "Keep a command here to run it again",
        symbolName: "plus.square.fill",
        tint: .green,
        target: .newSavedCommand
    )

    static func savedCommand(_ command: String) -> LauncherResult {
        LauncherResult(
            id: "saved-command:\(command)",
            title: command,
            subtitle: "Run in Quick Terminal",
            symbolName: "terminal",
            tint: .green,
            target: .savedCommand(command)
        )
    }
}

enum SavedCommandResults {
    /// The only result of the page that saves a command, or none until there is something to save.
    static func saving(_ query: String) -> [LauncherResult] {
        let command = query.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !command.isEmpty else { return [] }
        return [
            LauncherResult(
                id: LauncherResultID.saveCommand,
                title: "Save “\(command)”",
                subtitle: "Add it to the launcher and the favorites",
                symbolName: "plus.square.fill",
                tint: .green,
                target: .saveCommand(command)
            )
        ]
    }

    static func options(for command: String) -> [ResultOption] {
        [
            ResultOption(title: "Copy Command", symbolName: "doc.on.doc", action: .copy(command)),
            ResultOption(
                title: "Delete Command",
                symbolName: "trash",
                isDestructive: true,
                action: .deleteSavedCommand(command)
            )
        ]
    }
}
