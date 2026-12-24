import Foundation
import Testing
@testable import Beacon

extension TerminalSession {
    /// A session whose home is an empty directory, so the settings and the history of the person stay out of tests.
    static func isolated(shell: String = "/bin/zsh", settings: String = "", size: TerminalSize? = nil) -> TerminalSession {
        let home = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appending(path: "BeaconTerminalTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        // `resolvingSymlinksInPath` leaves out `/private`, which the shell reports.
        let resolvedHome = URL(filePath: "/private" + home.path, directoryHint: .isDirectory)
        try! FileManager.default.createDirectory(at: resolvedHome, withIntermediateDirectories: true)
        for name in [".zshrc", ".bash_profile"] {
            try! Data("PS1='$ '\n\(settings)\n".utf8).write(to: resolvedHome.appending(path: name))
        }
        let url = URL(filePath: shell)
        let environment = TerminalShell.environment(
            basedOn: ["HOME": resolvedHome.path, "PATH": "/usr/bin:/bin", "BASH_SILENCE_DEPRECATION_WARNING": "1"],
            shell: url
        )
        return TerminalSession(
            homeDirectory: resolvedHome, shell: TerminalShell(url: url, environment: environment), size: size
        )
    }

    /// The last lines the shell has printed, without the empty ones at the end.
    var text: String {
        screen.text(
            from: .init(row: max(screen.firstLineNumber, screen.firstRowNumber - 100), column: 0),
            to: .init(row: screen.firstRowNumber + size.rows - 1, column: size.columns)
        ).trimmingCharacters(in: .newlines)
    }

    private var size: TerminalSize {
        screen.size
    }

    func waitForPrompt() async throws {
        try await waitUntil { !isRunningProgram && screen.lines.last { !$0.isEmpty } == "$" }
    }

    /// Runs a command and waits until the shell asks for the next one.
    func run(_ command: String) async throws {
        try await waitForPrompt()
        let previousText = text
        send(command + "\r")
        try await waitUntil { text != previousText }
        try await waitForPrompt()
    }
}
