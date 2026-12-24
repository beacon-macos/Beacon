import Foundation
import Testing
@testable import Beacon

@MainActor
struct TerminalSessionTests {
    /// Runs real shells whose home is an empty directory, so the profile of the person does not matter.
    private func makeSession(shell: String = "/bin/zsh", named name: String) throws -> TerminalSession {
        let home = try temporaryDirectory().resolvingSymlinksInPath()
        return TerminalSession(
            history: TerminalHistory(defaults: isolatedDefaults(named: name + shell)),
            homeDirectory: home,
            shell: TerminalShell(
                url: URL(filePath: shell),
                environment: TerminalShell.environment(basedOn: ["HOME": home.path, "PATH": "/usr/bin:/bin"])
            )
        )
    }

    private func run(_ command: String, in session: TerminalSession) async throws {
        #expect(session.run(command))
        try await waitUntil { !session.isRunning }
    }

    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func outputErrorsAndExitCodesAreShown(shell: String) async throws {
        let session = try makeSession(shell: shell, named: #function)

        try await run("echo out; echo привіт >&2; exit 3", in: session)
        try await waitUntil { session.entries.last?.output.text == "out\nпривіт\n" }
        #expect(session.entries.last?.status == .exited(code: 3))

        try await run("true", in: session)
        #expect(session.entries.last?.status == .exited(code: 0))
        #expect(session.entries.count == 2)
    }

    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func directoryIsKeptBetweenCommands(shell: String) async throws {
        let session = try makeSession(shell: shell, named: #function)
        #expect(session.directoryPath == "~")

        try await run("mkdir -p 'my folder/inner' && cd 'my folder'", in: session)
        #expect(session.directoryPath == "~/my folder")
        #expect(session.directoryName == "my folder")

        try await run("cd inner; false", in: session)
        #expect(session.directoryPath == "~/my folder/inner")
        #expect(session.entries.last?.directoryPath == "~/my folder")

        try await run("rm -r ../inner", in: session)
        try await run("pwd", in: session)
        #expect(session.entries.last?.directoryPath == "~")
    }

    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func interruptStopsTheCommandAndItsChildren(shell: String) async throws {
        let session = try makeSession(shell: shell, named: #function)
        #expect(session.run("(sleep 60; echo late); echo later"))
        #expect(!session.run("echo second"))
        // Give the shell time to start the child.
        try await Task.sleep(for: .milliseconds(500))
        session.interrupt()
        try await waitUntil { !session.isRunning }

        #expect(session.entries.map(\.status) == [.stopped])
        #expect(session.entries.first?.output.text.contains("late") == false)
    }

    @Test func furtherInterruptsStopACommandThatIgnoresTheFirst() async throws {
        let session = try makeSession(named: #function)
        #expect(session.run("trap '' INT TERM; echo ready; while true; do sleep 0.1; done"))
        try await waitUntil { session.entries.first?.output.text == "ready\n" }

        session.interrupt()
        session.interrupt()
        try await Task.sleep(for: .milliseconds(300))
        #expect(session.isRunning)
        #expect(session.isStopping)

        session.interrupt()
        try await waitUntil { !session.isRunning }
        #expect(session.entries.first?.status == .stopped)
    }

    @Test func outputAppearsWhileTheCommandRuns() async throws {
        let session = try makeSession(named: #function)
        #expect(session.run("echo first; sleep 60"))
        try await waitUntil { session.entries.first?.output.text == "first\n" }
        #expect(session.isRunning)
        session.interrupt()
        try await waitUntil { !session.isRunning }
    }

    @Test func theEndOfALongOutputIsNotLost() async throws {
        let session = try makeSession(named: #function)
        for _ in 0..<5 {
            try await run("seq 1 100000", in: session)
            try await waitUntil { session.entries.last?.output.text.hasSuffix("\n99999\n100000\n") == true }
            #expect(session.entries.last?.output.isTruncated == true)
        }
    }

    @Test func typedLinesReachTheCommand() async throws {
        let session = try makeSession(named: #function)
        #expect(session.run("echo 'Name?'; read name; echo \"Hello, $name\""))
        try await waitUntil { session.entries.first?.output.text == "Name?\n" }
        #expect(session.interactiveScreen == nil)
        session.send("Beacon\n")
        try await waitUntil { !session.isRunning }
        #expect(session.entries.first?.output.text == "Name?\nBeacon\nHello, Beacon\n")
    }

    @Test func hiddenInputTakesTheKeysAndIsNotShown() async throws {
        let session = try makeSession(shell: "/bin/bash", named: #function)
        #expect(session.run("read -s -p 'Password:' secret; echo; echo \"${#secret} letters\""))
        try await waitUntil { session.interactiveScreen?.lines.first == "Password:" }
        session.send("hunter2\r")
        try await waitUntil { !session.isRunning }
        #expect(session.interactiveScreen == nil)
        #expect(session.entries.first?.output.text == "Password:\n7 letters\n")
        #expect(session.history.commands.contains { $0.contains("hunter2") } == false)
    }

    @Test func vimEditsAFile() async throws {
        let session = try makeSession(named: #function)
        #expect(session.run("/usr/bin/vim -u NONE note.txt; cat note.txt"))
        try await waitUntil { session.interactiveScreen?.lines.last?.contains("note.txt") == true }
        #expect(session.interactiveScreen?.isAlternate == true)

        session.send("ihello from vim")
        try await waitUntil { session.interactiveScreen?.lines.first == "hello from vim" }
        session.send("\u{1B}:wq\r")
        try await waitUntil { !session.isRunning }

        // What vim drew is gone, and only the output of `cat` stays.
        #expect(session.interactiveScreen == nil)
        #expect(session.entries.first?.status == .exited(code: 0))
        #expect(session.entries.first?.output.text.hasSuffix("hello from vim\n") == true)
        #expect(session.entries.first?.output.text.contains("~") == false)
    }

    @Test func theScreenIsGoneAfterAProgramEnds() async throws {
        let session = try makeSession(named: #function)
        for _ in 0..<5 {
            #expect(session.run("stty -icanon -echo; dd bs=1 count=1 >/dev/null 2>&1; seq 1 2000"))
            try await waitUntil { session.interactiveScreen != nil }
            session.send("q")
            try await waitUntil { !session.isRunning }
            // The last update may still be on its way.
            try await Task.sleep(for: .milliseconds(150))
            #expect(session.interactiveScreen == nil)
        }
    }

    @Test func aProgramThatTakesEveryKeyCanBeStopped() async throws {
        let session = try makeSession(named: #function)
        #expect(session.run("/usr/bin/vim -u NONE"))
        try await waitUntil { session.interactiveScreen?.isAlternate == true }
        session.interrupt()
        try await waitUntil { !session.isRunning }
        #expect(session.entries.first?.status == .stopped)
        #expect(session.interactiveScreen == nil)
    }

    @Test func clearRemovesFinishedCommands() async throws {
        let session = try makeSession(named: #function)
        try await run("echo one", in: session)
        #expect(session.run("clear"))
        #expect(session.entries.isEmpty)
        #expect(!session.isRunning)
        #expect(session.history.commands == ["echo one", "clear"])
        #expect(!session.run("  "))
    }

    @Test func onlyShellsWithTheSyntaxOfTheWrapperAreUsed() {
        #expect(TerminalShell.supportedURL(forShellPath: "/bin/bash").path == "/bin/bash")
        #expect(TerminalShell.supportedURL(forShellPath: "/opt/homebrew/bin/fish").path == "/bin/zsh")
        #expect(TerminalShell.supportedURL(forShellPath: "/missing/zsh").path == "/bin/zsh")
        #expect(TerminalShell.supportedURL(forShellPath: nil).path == "/bin/zsh")
        #expect(TerminalShell.environment(basedOn: [:])["LC_CTYPE"] == "UTF-8")
        #expect(TerminalShell.environment(basedOn: ["LANG": "uk_UA.UTF-8"])["LC_CTYPE"] == nil)
    }
}
