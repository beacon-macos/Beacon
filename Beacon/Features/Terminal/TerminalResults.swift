import Foundation

extension LauncherResult {
    /// Opens the terminal page, where it is the only result and provides the options.
    static let terminal = LauncherResult(
        id: LauncherResultID.terminal,
        title: "Quick Terminal",
        subtitle: "Run shell commands, or type > to start one",
        symbolName: "terminal.fill",
        tint: .green,
        target: .terminal
    )
}

/// The options of the terminal page.
enum TerminalResults {
    private static let terminalBundleIdentifier = "com.apple.Terminal"

    static func options(for session: TerminalSession) -> [ResultOption] {
        var options = [
            ResultOption(title: "Back to All Results", symbolName: "arrow.uturn.backward", action: .leaveTerminal),
            ResultOption(
                title: "Save Command…", symbolName: "plus.square", action: .newSavedCommand(session.recentCommand)
            ),
            ResultOption(
                title: "Open “\(session.directoryName)” in Terminal",
                symbolName: "macwindow",
                action: .openFolder(session.directory, application: terminalBundleIdentifier)
            )
        ]
        if session.isRunningProgram {
            options.append(ResultOption(
                title: "Stop “\(session.programName ?? "Program")”",
                symbolName: "stop",
                isDestructive: true,
                action: .stopTerminalProgram
            ))
        } else {
            options.append(ResultOption(title: "Clear Output", symbolName: "eraser", action: .clearTerminal))
        }
        return options
    }
}
