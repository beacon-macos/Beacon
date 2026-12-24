import Foundation
import Testing
@testable import Beacon

/// Each test runs a real shell, so they take turns.
@MainActor
@Suite(.serialized)
struct TerminalSessionTests {
    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func tabCompletesCommandsAndFiles(shell: String) async throws {
        let session = TerminalSession.isolated(shell: shell)
        session.start()
        defer { session.hangUp() }
        try await session.run("echo completed > unmistakable-name.txt")
        session.send("cat unmis\t")
        try await waitUntil { session.text.hasSuffix("$ cat unmistakable-name.txt") }
        session.send("\r")
        try await waitUntil { session.text.hasSuffix("cat unmistakable-name.txt\ncompleted\n$") }
    }

    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func settingsVariablesAndTheDirectoryAreKept(shell: String) async throws {
        let session = TerminalSession.isolated(shell: shell, settings: "alias greet='echo hello from an alias'")
        #expect(!session.isRunning)
        session.start()
        defer { session.hangUp() }
        #expect(session.isRunning)
        #expect(session.directoryPath == "~")

        try await session.run("greet")
        try await session.run("export NAME=привіт")
        try await session.run("mkdir -p 'my folder' && cd 'my folder'")
        try await session.run("echo $NAME")
        #expect(session.text.contains("\nhello from an alias\n"))
        #expect(session.text.hasSuffix("\nпривіт\n$"))
        try await waitUntil { session.directoryPath == "~/my folder" }
        #expect(session.directoryName == "my folder")
    }

    @Test func programsAreNoticedAndInterrupted() async throws {
        let session = TerminalSession.isolated()
        var endCount = 0
        session.onProgramEnd = { endCount += 1 }
        session.start()
        defer { session.hangUp() }
        try await session.waitForPrompt()
        endCount = 0

        // It prints nothing, so only a later look can notice it.
        session.send("sleep 60\r")
        try await waitUntil { session.programName == "sleep" }
        #expect(session.isRunningProgram)
        session.type("rm")
        session.send("\u{3}")
        try await waitUntil { session.programName == nil }
        #expect(!session.isRunningProgram)
        #expect(endCount == 1)
        #expect(!session.text.contains("rm"))
    }

    @Test func aProgramThatIgnoresTheFirstRequestIsStopped() async throws {
        let session = TerminalSession.isolated()
        session.start()
        defer { session.hangUp() }
        try await session.waitForPrompt()
        session.send("sh -c 'trap \"\" INT TERM; echo ready; while true; do sleep 0.1; done'\r")
        try await waitUntil { session.text.hasSuffix("\nready") && session.programName != nil }

        session.stopProgram()
        try await Task.sleep(for: .milliseconds(300))
        #expect(session.isRunningProgram)
        session.stopProgram()
        try await waitUntil { !session.isRunningProgram }
        #expect(session.isRunning)
    }

    @Test func vimEditsAFile() async throws {
        let session = TerminalSession.isolated()
        session.start()
        defer { session.hangUp() }
        try await session.waitForPrompt()
        session.send("/usr/bin/vim -u NONE note.txt\r")
        try await waitUntil { session.screen.isAlternate && session.screen.lines.last?.contains("note.txt") == true }
        try await waitUntil { session.programName == "vim" }

        session.send("ihello from vim")
        try await waitUntil { session.screen.lines.first == "hello from vim" }
        session.send("\u{1B}:wq\r")
        try await waitUntil { !session.screen.isAlternate }
        try await session.run("cat note.txt")
        #expect(session.text.hasSuffix("$ cat note.txt\nhello from vim\n$"))
        #expect(!session.text.contains("~"))
    }

    @Test func passwordsAreNotShown() async throws {
        let session = TerminalSession.isolated()
        session.start()
        defer { session.hangUp() }
        try await session.waitForPrompt()
        session.send("read -s 'secret?Password:'; echo; echo ${#secret} letters\r")
        try await waitUntil { session.text.hasSuffix("\nPassword:") }
        session.send("hunter2\r")
        try await waitUntil { session.text.hasSuffix("\nPassword:\n7 letters\n$") }
        #expect(!session.text.contains("hunter2"))
    }

    @Test func longOutputIsKeptUpToALimit() async throws {
        let session = TerminalSession.isolated()
        session.start()
        defer { session.hangUp() }
        try await session.waitForPrompt()
        session.send("seq 1 50000\r")
        try await waitUntil { session.text.hasSuffix("\n49999\n50000\n$") }
        let count = session.screen.scrollback.count
        #expect((TerminalScreen.maximumScrollbackCount...TerminalScreen.maximumScrollbackCount + 500).contains(count))
    }

    @Test func clearKeepsTheTypedCommand() async throws {
        let session = TerminalSession.isolated(size: TerminalSize(columns: 40, rows: 5))
        session.start()
        defer { session.hangUp() }
        try await session.run("seq 1 20")
        #expect(session.screen.scrollback.count > 10)
        session.type("echo one\necho two")
        try await waitUntil { session.text.hasSuffix("$ echo one echo two") }
        session.clear()
        try await waitUntil { session.text == "$ echo one echo two" }
        #expect(session.screen.scrollback.isEmpty)
    }

    @Test func exitEndsTheShellAndANewOneCanStart() async throws {
        let session = TerminalSession.isolated()
        var messages: [String?] = []
        session.onEnd = { messages.append($0) }
        session.start()
        try await session.run("cd /usr")
        session.send("exit\r")
        try await waitUntil { !session.isRunning }
        #expect(messages == [nil])

        session.start()
        defer { session.hangUp() }
        #expect(session.directoryPath == "~")
        #expect(session.text.isEmpty)
        try await session.waitForPrompt()
    }

    @Test func aShellThatFailsRightAwayIsReported() async throws {
        let failing = TerminalSession.isolated(shell: "/usr/bin/false")
        var message: String?
        failing.onEnd = { message = $0 }
        failing.start()
        try await waitUntil { message != nil }
        #expect(message == "false ended with exit code 1 right after it started")
        #expect(!failing.isRunning)
    }

    @Test func hangUpEndsTheShellAndItsPrograms() async throws {
        let session = TerminalSession.isolated()
        session.start()
        try await session.waitForPrompt()
        session.send("sleep 60\r")
        try await waitUntil { session.programName == "sleep" }
        session.hangUp()
        try await waitUntil { !session.isRunning }
    }

    @Test func theShellOfTheAccountIsUsed() {
        #expect(TerminalShell.usableURL(forShellPath: "/bin/bash").path == "/bin/bash")
        #expect(TerminalShell.usableURL(forShellPath: "/bin/tcsh").path == "/bin/tcsh")
        #expect(TerminalShell.usableURL(forShellPath: "/usr/bin/false").path == "/bin/zsh")
        #expect(TerminalShell.usableURL(forShellPath: "/missing/fish").path == "/bin/zsh")
        #expect(TerminalShell.usableURL(forShellPath: nil).path == "/bin/zsh")

        let shell = URL(filePath: "/bin/zsh")
        let environment = TerminalShell.environment(basedOn: ["TERM_PROGRAM": "Apple_Terminal"], shell: shell)
        #expect(environment["LC_CTYPE"] == "UTF-8")
        #expect(environment["SHELL"] == "/bin/zsh")
        #expect(environment["TERM_PROGRAM"] == "Beacon")
        #expect(TerminalShell.environment(basedOn: ["LANG": "uk_UA.UTF-8"], shell: shell)["LC_CTYPE"] == nil)
        #expect(TerminalShell(url: shell, environment: [:]).arguments == ["-zsh"])
    }
}
