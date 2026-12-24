import Foundation
import Observation

/// Runs one command at a time and keeps what they printed while the launcher is hidden.
///
/// Most commands only print, and their output is text. A program that takes over the terminal, such as vim, or asks for
/// a password gets the whole page and every key until it ends.
@MainActor
@Observable
final class TerminalSession {
    struct Entry: Identifiable, Equatable {
        enum Status: Equatable {
            case running
            case exited(code: Int32)
            case stopped
            case failed(message: String)
        }

        let id = UUID()
        let command: String
        /// The directory the command ran in, as shown to the person.
        let directoryPath: String
        var output = TerminalCommand.Output()
        var status = Status.running
    }

    static let maximumEntryCount = 50

    private(set) var entries: [Entry] = []
    private(set) var directory: URL
    /// The screen of the running program while it wants every key that is typed.
    private(set) var interactiveScreen: TerminalScreen?
    /// Whether ⌃C was pressed since the running command started.
    private(set) var isStopping = false

    @ObservationIgnored let history: TerminalHistory
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private let homeDirectory: URL
    @ObservationIgnored private let shell: TerminalShell
    @ObservationIgnored private let screenSize: TerminalSize
    @ObservationIgnored private var latestScreen: TerminalScreen?
    /// How many checks in a row found that the program wants keys. Some do for a moment without waiting for any.
    @ObservationIgnored private var keyRequestCount = 0
    private var runningCommand: TerminalCommand?

    init(
        history: TerminalHistory,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        shell: TerminalShell = .login,
        screenSize: TerminalSize? = nil
    ) {
        self.history = history
        self.homeDirectory = homeDirectory
        self.shell = shell
        self.screenSize = screenSize ?? TerminalMetrics.screenSize
        directory = homeDirectory
    }

    var isRunning: Bool {
        runningCommand != nil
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

    /// Returns whether the command was accepted. Nothing runs next to another command.
    @discardableResult
    func run(_ text: String) -> Bool {
        let command = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isRunning, !command.isEmpty else { return false }
        history.record(text)

        // The shell has no screen that its own `clear` could clear.
        if command == "clear" {
            clear()
            return true
        }

        // The directory may have been deleted since the last command.
        if !FileManager.default.fileExists(atPath: directory.path) {
            directory = homeDirectory
        }
        let entry = Entry(command: command, directoryPath: directoryPath)
        entries = (entries + [entry]).suffix(Self.maximumEntryCount)

        do {
            let terminalCommand = try TerminalCommand(command, in: directory, shell: shell, size: screenSize)
            isStopping = false
            keyRequestCount = 0
            runningCommand = terminalCommand
            terminalCommand.start(
                onUpdate: { [weak self] output, screen in self?.show(output, screen, of: entry.id) },
                onExit: { [weak self] exit in self?.finish(entry.id, with: exit) }
            )
            watchForKeyRequests(of: terminalCommand)
        } catch {
            update(entry.id) { $0.status = .failed(message: error.localizedDescription) }
        }
        return true
    }

    /// Passes typed text or keys to the running program.
    func send(_ input: String) {
        runningCommand?.send(input)
    }

    /// Stops the running command. Trying again stops one that ignored it.
    func interrupt() {
        guard let runningCommand else { return }
        isStopping = true
        if interactiveScreen == nil {
            runningCommand.interrupt()
        } else {
            runningCommand.stop()
        }
    }

    /// Ends the running command because Beacon quits.
    func hangUp() {
        runningCommand?.hangUp()
    }

    /// Removes what finished commands printed.
    func clear() {
        entries.removeAll { $0.status != .running }
    }

    private func finish(_ id: Entry.ID, with exit: TerminalCommand.Exit) {
        let wasStopped = isStopping && exit.code != 0
        update(id) { $0.status = wasStopped ? .stopped : .exited(code: exit.code) }
        if let directory = exit.directory {
            self.directory = directory
        }
        runningCommand = nil
        interactiveScreen = nil
        latestScreen = nil
        isStopping = false
        onFinish?()
    }

    private func show(_ output: TerminalCommand.Output, _ screen: TerminalScreen, of id: Entry.ID) {
        // An update that was on its way when the command ended must not bring its screen back.
        if isRunning, entries.last?.id == id {
            latestScreen = screen
            updateInteractiveScreen()
        }
        if entries.last?.id != id || entries.last?.output != output {
            update(id) { $0.output = output }
        }
    }

    /// Nothing tells when a program changes the settings of its terminal, so they have to be checked.
    private func watchForKeyRequests(of command: TerminalCommand) {
        Task { [weak self] in
            while let self, runningCommand === command {
                keyRequestCount = command.wantsKeys ? keyRequestCount + 1 : 0
                updateInteractiveScreen()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func updateInteractiveScreen() {
        let isInteractive = latestScreen?.isAlternate == true || keyRequestCount >= 2
        let screen = isInteractive ? latestScreen ?? TerminalScreen(size: screenSize) : nil
        if screen != interactiveScreen {
            interactiveScreen = screen
        }
    }

    private func update(_ id: Entry.ID, _ change: (inout Entry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
    }
}
