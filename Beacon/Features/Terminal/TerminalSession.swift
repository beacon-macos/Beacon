import Foundation
import Observation

/// The shell of the terminal page. It starts when the page opens for the first time and keeps running while the
/// launcher is hidden, until the person exits it or Beacon quits.
@MainActor
@Observable
final class TerminalSession {
    private(set) var screen: TerminalScreen
    /// The current directory of the shell.
    private(set) var directory: URL
    /// The program that runs in the shell, or `nil` while the shell waits for a command.
    private(set) var programName: String?

    /// A program ended, and the shell waits for a command again.
    @ObservationIgnored var onProgramEnd: (() -> Void)?
    /// The shell ended, with a message when it could not be used.
    @ObservationIgnored var onEnd: ((String?) -> Void)?

    @ObservationIgnored private let homeDirectory: URL
    @ObservationIgnored private let shell: TerminalShell
    @ObservationIgnored private let size: TerminalSize
    @ObservationIgnored private var terminal: PseudoTerminal?
    @ObservationIgnored private var publisher: TerminalScreenPublisher?
    @ObservationIgnored private var startDate = Date.distantPast
    @ObservationIgnored private var statusCheck: Task<Void, Never>?
    /// The program that was asked to stop, which is not asked a second time.
    @ObservationIgnored private var stoppedGroup: pid_t?
    @ObservationIgnored private var commandReader = TerminalCommandReader()

    init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        shell: TerminalShell = .login,
        size: TerminalSize? = nil
    ) {
        self.homeDirectory = homeDirectory
        self.shell = shell
        self.size = size ?? TerminalMetrics.screenSize
        directory = homeDirectory
        screen = TerminalScreen(size: self.size)
    }

    var isRunning: Bool {
        terminal != nil
    }

    /// Whether the shell runs a program right now instead of waiting for a command.
    var isRunningProgram: Bool {
        terminal?.foregroundProgram != nil
    }

    var shellName: String {
        shell.url.lastPathComponent
    }

    /// The path of the current directory with `~` for the home directory.
    var directoryPath: String {
        let path = directory.path
        let homePath = homeDirectory.path
        if path == homePath { return "~" }
        return path.hasPrefix(homePath + "/") ? "~" + path.dropFirst(homePath.count) : path
    }

    var directoryName: String {
        directoryPath == "~" ? "~" : directory.lastPathComponent
    }

    /// The command that is being typed or ran last, as far as the screen tells, or an empty string.
    var recentCommand: String {
        commandReader.command(on: screen)
    }

    /// Starts the shell unless it runs already.
    func start() {
        guard terminal == nil else { return }
        screen = TerminalScreen(size: size)
        commandReader = TerminalCommandReader()
        directory = homeDirectory
        startDate = .now
        do {
            let terminal = try PseudoTerminal(
                executableURL: shell.url,
                arguments: shell.arguments,
                environment: shell.environment.merging(["PWD": homeDirectory.path]) { $1 },
                directory: homeDirectory,
                size: size
            )
            let publisher = TerminalScreenPublisher(size: size) { [weak self, weak terminal] screen in
                guard let self, let terminal, terminal === self.terminal else { return }
                self.screen = screen
                commandReader.screenDidChange(to: screen)
                updateStatus()
                checkStatusLater()
            }
            self.terminal = terminal
            self.publisher = publisher
            terminal.start(
                onOutput: { [weak terminal] data in
                    let reply = publisher.append(data)
                    if !reply.isEmpty {
                        terminal?.write(reply)
                    }
                },
                onExit: { [weak self] code in
                    Task { @MainActor [weak self] in self?.finish(withExitCode: code) }
                }
            )
        } catch {
            onEnd?(error.localizedDescription)
        }
    }

    /// Passes typed text or keys to the shell or the program that runs in it.
    func send(_ input: String) {
        if !isRunningProgram {
            commandReader.willSend(input, on: screen)
        }
        terminal?.write(Data(input.utf8))
    }

    /// Types a command for the person to complete or run. A program that runs would take it for something else.
    func type(_ command: String) {
        guard !command.isEmpty, !isRunningProgram else { return }
        send(String(command.map { $0.isNewline ? " " : $0 }))
    }

    /// Runs a command in place of what is typed already, and starts the shell if necessary.
    func run(_ command: String) {
        guard !isRunningProgram else { return }
        if isRunning {
            // In zsh and bash, ⌃Y brings back what this deletes.
            send("\(ControlCharacter.endOfLine)\(ControlCharacter.clearLine)")
        } else {
            start()
        }
        send(TerminalKeys.input(forPasted: command, isBracketed: screen.bracketsPastedText))
        send(String(ControlCharacter.returnKey))
    }

    /// Asks the running program to end. Trying again ends it without asking.
    func stopProgram() {
        guard let group = terminal?.foregroundProgram else { return }
        terminal?.send(signal: group == stoppedGroup ? SIGKILL : SIGTERM, toGroup: group)
        stoppedGroup = group
    }

    /// Clears the screen and what has scrolled off it, but keeps the command that is being typed.
    func clear() {
        guard !isRunningProgram else { return }
        publisher?.clearScrollback()
        send(String(ControlCharacter.clearScreen))
    }

    /// Tells the shell that its terminal is gone, as closing a terminal window does.
    func hangUp() {
        terminal?.hangUp()
    }

    private func finish(withExitCode code: Int32) {
        terminal = nil
        publisher = nil
        statusCheck?.cancel()
        programName = nil
        // A shell that ends by itself right away has a problem that would otherwise go unnoticed.
        let failedToStart = code != 0 && Date.now.timeIntervalSince(startDate) < 1
        onEnd?(failedToStart ? "\(shellName) ended with exit code \(code) right after it started" : nil)
        onProgramEnd?()
    }

    private func updateStatus() {
        guard let terminal else { return }
        if let directory = terminal.currentDirectory, directory.path != self.directory.path {
            self.directory = directory
        }
        let programName = terminal.foregroundProgram.map { PseudoTerminal.name(ofProcess: $0) ?? "program" }
        guard programName != self.programName else { return }
        self.programName = programName
        if programName == nil {
            stoppedGroup = nil
            onProgramEnd?()
        }
    }

    /// A program that starts without printing anything is noticed only by looking again.
    private func checkStatusLater() {
        statusCheck?.cancel()
        statusCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            self?.updateStatus()
        }
    }
}
