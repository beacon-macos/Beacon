import Foundation
import Synchronization

/// A shell command that runs in the background in a terminal of its own.
@MainActor
final class TerminalCommand {
    nonisolated struct Output: Equatable, Sendable {
        var text = ""
        var isTruncated = false
    }

    nonisolated struct Exit: Sendable {
        let code: Int32
        /// Where the command left the shell, or `nil` when it was stopped before the shell could tell.
        let directory: URL?
    }

    /// Runs the command in the shell itself, so `cd` works, and saves the directory in which the shell ends.
    private static let script = """
        __beacon_command=$1 __beacon_directory_file=$2; shift 2
        trap 'pwd >| "$__beacon_directory_file"' EXIT
        eval "$__beacon_command"
        """

    private let terminal: PseudoTerminal
    private let directoryFileURL: URL
    private let size: TerminalSize
    /// Each further attempt to stop the command is harder to ignore than the one before. The first one is ⌃C.
    private var remainingSignals = [SIGINT, SIGTERM, SIGKILL]

    init(_ command: String, in directory: URL, shell: TerminalShell, size: TerminalSize) throws {
        self.size = size
        directoryFileURL = FileManager.default.temporaryDirectory
            .appending(path: "BeaconTerminal-\(UUID().uuidString)")
        terminal = try PseudoTerminal(
            executableURL: shell.url,
            arguments: [shell.url.lastPathComponent, "-l", "-c", Self.script, shell.url.lastPathComponent]
                + [command, directoryFileURL.path],
            // Without PWD, the shell would replace symbolic links in the path with the folders they lead to.
            environment: shell.environment.merging(["PWD": directory.path]) { $1 },
            directory: directory,
            size: size
        )
    }

    /// Calls `onUpdate` with everything written so far and the screen it results in, and `onExit` after the last update.
    func start(
        onUpdate: @escaping @MainActor @Sendable (Output, TerminalScreen) -> Void,
        onExit: @escaping @MainActor @Sendable (Exit) -> Void
    ) {
        let publisher = OutputPublisher(screen: TerminalScreen(size: size), onUpdate: onUpdate)
        let directoryFileURL = directoryFileURL
        terminal.start(
            onOutput: { [terminal] data in
                let reply = publisher.append(data)
                if !reply.isEmpty {
                    terminal.write(reply)
                }
            },
            onExit: { code in
                let exit = Exit(code: code, directory: Self.takeDirectory(from: directoryFileURL))
                DispatchQueue.main.async {
                    publisher.publish()
                    onExit(exit)
                }
            }
        )
    }

    var wantsKeys: Bool {
        terminal.wantsKeys
    }

    func send(_ input: String) {
        terminal.write(Data(input.utf8))
    }

    /// Presses ⌃C, which reaches programs of other users such as sudo too, and uses stronger signals after that.
    func interrupt() {
        let signal = nextSignal()
        if signal == SIGINT {
            send("\u{3}")
        } else {
            terminal.send(signal: signal)
        }
    }

    /// Stops a program that takes ⌃C as an ordinary key.
    func stop() {
        remainingSignals.removeAll { $0 == SIGINT }
        terminal.send(signal: nextSignal())
    }

    /// Tells the command that its terminal is gone, as closing a terminal window does.
    func hangUp() {
        terminal.send(signal: SIGHUP)
    }

    private func nextSignal() -> Int32 {
        remainingSignals.count > 1 ? remainingSignals.removeFirst() : SIGKILL
    }

    private nonisolated static func takeDirectory(from fileURL: URL) -> URL? {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard let contents = try? String(contentsOf: fileURL, encoding: .utf8), contents.hasPrefix("/") else {
            return nil
        }
        return URL(filePath: String(contents.dropLast()), directoryHint: .isDirectory)
    }
}

/// Passes output to the main actor at most every few milliseconds, however fast the command writes.
private nonisolated final class OutputPublisher: Sendable {
    private struct State {
        var output = TerminalOutput()
        var screen: TerminalScreen
        var isScheduled = false
    }

    private let state: Mutex<State>
    private let onUpdate: @MainActor @Sendable (TerminalCommand.Output, TerminalScreen) -> Void

    init(
        screen: TerminalScreen,
        onUpdate: @escaping @MainActor @Sendable (TerminalCommand.Output, TerminalScreen) -> Void
    ) {
        state = Mutex(State(screen: screen))
        self.onUpdate = onUpdate
    }

    /// Returns what the terminal answers when the program asks it something.
    func append(_ data: Data) -> Data {
        let (delay, reply) = state.withLock { state -> (DispatchTimeInterval?, Data) in
            state.output.append(data)
            state.screen.append(data)
            defer { state.isScheduled = true }
            // A full screen shows typed keys, so it has to follow them closely.
            let delay = DispatchTimeInterval.milliseconds(state.screen.isAlternate ? 12 : 50)
            return (state.isScheduled ? nil : delay, state.screen.takeReply())
        }
        if let delay {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in publish() }
        }
        return reply
    }

    @MainActor
    func publish() {
        let (output, screen) = state.withLock { state in
            state.isScheduled = false
            return (
                TerminalCommand.Output(text: state.output.text, isTruncated: state.output.isTruncated),
                state.screen
            )
        }
        onUpdate(output, screen)
    }
}
