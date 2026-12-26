import Foundation
import Observation

@MainActor
@Observable
final class TerminalSession {
    private static let statusCheckDelay = Duration.milliseconds(200)
    private static let failedStartDuration: TimeInterval = 1

    private(set) var screen: TerminalScreen
    private(set) var directory: URL
    private(set) var programName: String?

    @ObservationIgnored var onProgramEnd: (() -> Void)?
    @ObservationIgnored var onEnd: ((String?) -> Void)?

    @ObservationIgnored private let homeDirectory: URL
    @ObservationIgnored private let shell: TerminalShell
    @ObservationIgnored private let size: TerminalSize
    @ObservationIgnored private var terminal: PseudoTerminal?
    @ObservationIgnored private var publisher: TerminalScreenPublisher?
    @ObservationIgnored private var startDate = Date.distantPast
    @ObservationIgnored private var statusCheck: Task<Void, Never>?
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

    var isRunningProgram: Bool {
        terminal?.foregroundProgram != nil
    }

    var shellName: String {
        shell.url.lastPathComponent
    }

    var directoryPath: String {
        let path = directory.path
        let homePath = homeDirectory.path
        if path == homePath { return "~" }
        return path.hasPrefix(homePath + "/") ? "~" + path.dropFirst(homePath.count) : path
    }

    var directoryName: String {
        directoryPath == "~" ? "~" : directory.lastPathComponent
    }

    var recentCommand: String {
        commandReader.command(on: screen)
    }

    func start() {
        guard terminal == nil else { return }
        screen = TerminalScreen(size: size)
        commandReader = TerminalCommandReader()
        directory = homeDirectory
        startDate = .now
        do {
            let terminal = try launchShell()
            let publisher = makePublisher(for: terminal)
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

    private func launchShell() throws -> PseudoTerminal {
        try PseudoTerminal(
            executableURL: shell.url,
            arguments: shell.arguments,
            environment: shell.environment.merging(["PWD": homeDirectory.path]) { $1 },
            directory: homeDirectory,
            size: size
        )
    }

    private func makePublisher(for terminal: PseudoTerminal) -> TerminalScreenPublisher {
        TerminalScreenPublisher(size: size) { [weak self, weak terminal] screen in
            guard let self, let terminal, terminal === self.terminal else { return }
            self.screen = screen
            commandReader.screenDidChange(to: screen)
            updateStatus()
            checkStatusLater()
        }
    }

    func send(_ input: String) {
        if !isRunningProgram {
            commandReader.willSend(input, on: screen)
        }
        terminal?.write(Data(input.utf8))
    }

    /// A program that runs would take the command for something else.
    func type(_ command: String) {
        guard !command.isEmpty, !isRunningProgram else { return }
        send(String(command.map { $0.isNewline ? " " : $0 }))
    }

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

    func stopProgram() {
        guard let group = terminal?.foregroundProgram else { return }
        terminal?.send(signal: group == stoppedGroup ? SIGKILL : SIGTERM, toGroup: group)
        stoppedGroup = group
    }

    func clear() {
        guard !isRunningProgram else { return }
        publisher?.clearScrollback()
        send(String(ControlCharacter.clearScreen))
    }

    func hangUp() {
        terminal?.hangUp()
    }

    private func finish(withExitCode code: Int32) {
        terminal = nil
        publisher = nil
        statusCheck?.cancel()
        programName = nil
        // A shell that ends by itself right away has a problem that would otherwise go unnoticed.
        let failedToStart = code != 0 && Date.now.timeIntervalSince(startDate) < Self.failedStartDuration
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
            try? await Task.sleep(for: Self.statusCheckDelay)
            guard !Task.isCancelled else { return }
            self?.updateStatus()
        }
    }
}
