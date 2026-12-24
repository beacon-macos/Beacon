import Foundation

extension LauncherResult {
    /// Opens the terminal page. On that page, it is the only result, and running it runs the typed command.
    static let terminal = LauncherResult(
        id: LauncherResultID.terminal,
        title: "Quick Terminal",
        subtitle: "Run a shell command, or type > to start one",
        symbolName: "terminal.fill",
        tint: .green,
        target: .terminal
    )
}

/// The options of the terminal page.
enum TerminalResults {
    private static let terminalBundleIdentifier = "com.apple.Terminal"

    static func options(for session: TerminalSession) -> [ResultOption] {
        var options: [ResultOption] = []
        if session.isRunning {
            options.append(ResultOption(
                title: "Leave It Running and Go Back", symbolName: "arrow.uturn.backward", action: .leaveTerminal
            ))
            options.append(ResultOption(
                title: "Stop “\(session.entries.last?.command ?? "")”",
                symbolName: "stop",
                isDestructive: true,
                action: .stopTerminalCommand
            ))
        }
        if let output = session.entries.last?.output.text.trimmingCharacters(in: .newlines), !output.isEmpty {
            options.append(ResultOption(title: "Copy Last Output", symbolName: "doc.on.doc", action: .copy(output)))
        }
        options.append(ResultOption(
            title: "Open “\(session.directoryName)” in Terminal",
            symbolName: "macwindow",
            action: .openFolder(session.directory, application: terminalBundleIdentifier)
        ))
        if session.entries.contains(where: { $0.status != .running }) {
            options.append(ResultOption(title: "Clear Output", symbolName: "eraser", action: .clearTerminal))
        }
        if !session.history.commands.isEmpty {
            options.append(ResultOption(
                title: "Delete Command History",
                symbolName: "trash",
                isDestructive: true,
                confirmationTitle: "Confirm Delete History",
                action: .deleteCommandHistory
            ))
        }
        return options
    }
}
