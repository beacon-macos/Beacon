import Foundation
import Testing
@testable import Beacon

/// Some tests run a real shell, so they take turns.
@MainActor
@Suite(.serialized)
struct SavedCommandTests {
    private func save(_ command: String, in model: LauncherModel) {
        model.query = "save terminal command"
        model.runSelected()
        model.query = command
        model.runSelected()
    }

    @Test func aSavedCommandBecomesAFavoriteThatStays() {
        let defaults = isolatedDefaults(named: #function)
        let model = LauncherModel(defaults: defaults)
        model.query = "save terminal command"
        #expect(model.selectedResult?.target == .newSavedCommand)
        model.runSelected()
        #expect(model.results.isEmpty)
        #expect(model.query.isEmpty)
        model.query = "  "
        #expect(model.results.isEmpty)
        model.query = " git pull --rebase "
        #expect(model.results.map(\.target) == [.saveCommand("git pull --rebase")])
        #expect(!model.hasOptionsForSelection)
        model.runSelected()

        #expect(!model.isShowingPage)
        #expect(model.selectedResult?.target == .savedCommand("git pull --rebase"))
        save("git pull --rebase", in: model)
        #expect(model.results.filter { $0.title == "git pull --rebase" }.count == 1)

        let nextModel = LauncherModel(defaults: defaults)
        #expect(nextModel.results.last?.target == .savedCommand("git pull --rebase"))
        nextModel.query = "rebase"
        #expect(nextModel.selectedResult?.target == .savedCommand("git pull --rebase"))
        nextModel.query = "run in quick"
        #expect(!nextModel.results.contains { $0.title == "git pull --rebase" })
    }

    @Test func savedCommandsCanBeDeletedAndLeaveTheFavorites() {
        let defaults = isolatedDefaults(named: #function)
        let model = LauncherModel(defaults: defaults)
        save("make test", in: model)
        #expect(model.chooseOption(.toggleFavorite))
        #expect(!model.results.contains { $0.title == "make test" })
        model.query = "make test"
        #expect(model.selectedResult?.title == "make test")

        save("make test", in: model)
        #expect(model.chooseOption(.deleteSavedCommand("make test")))
        #expect(!model.results.contains { $0.title == "make test" })
        model.query = "make test"
        #expect(!model.results.contains { $0.title == "make test" })
        #expect(FavoritesStore(defaults: defaults).ids == [LauncherResultID.settings])
        #expect(SavedCommandsStore(defaults: defaults).commands.isEmpty)
    }

    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func savedCommandsRunInTheTerminal(shell: String) async throws {
        let terminal = TerminalSession.isolated(shell: shell)
        let model = LauncherModel(defaults: isolatedDefaults(named: "\(#function)\(shell)"), terminal: terminal)
        defer { terminal.hangUp() }
        // The shell starts only now.
        save("echo \"it's  $((40 + 2))\"", in: model)
        model.runSelected()
        #expect(model.isShowingTerminal)
        try await waitUntil { terminal.text.hasSuffix("\nit's  42\n$") }

        // What is typed already must not become a part of the command.
        terminal.send("rm -rf")
        try await waitUntil { terminal.text.hasSuffix("$ rm -rf") }
        model.goBack()
        model.query = "echo"
        model.runSelected()
        try await waitUntil { terminal.text.hasSuffix("$ echo \"it's  $((40 + 2))\"\nit's  42\n$") }
        #expect(!terminal.text.contains("rm -rfecho"))
    }

    @Test func aRunningProgramDoesNotGetTheCommand() async throws {
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        defer { terminal.hangUp() }
        save("echo no", in: model)
        terminal.start()
        try await terminal.waitForPrompt()
        terminal.send("cat\r")
        try await waitUntil { terminal.programName == "cat" }
        model.runSelected()
        #expect(!model.isShowingTerminal)
        #expect(model.errorMessage == "“cat” still runs in Quick Terminal. End it to run “echo no”.")
        #expect(!terminal.text.contains("echo no"))
    }

    @Test func theLastCommandIsSuggested() async throws {
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        defer { terminal.hangUp() }
        model.openTerminal()
        try await terminal.run("echo one > name.txt")
        terminal.send("cat na\t")
        try await waitUntil { terminal.text.hasSuffix("$ cat name.txt") }
        #expect(terminal.recentCommand == "cat name.txt")
        terminal.send("\r")
        try await waitUntil { terminal.text.hasSuffix("\none\n$") }

        // A program's input is not a command.
        terminal.send("cat\r")
        try await waitUntil { terminal.programName == "cat" }
        terminal.send("input\r")
        try await waitUntil { terminal.text.hasSuffix("input\ninput") }
        #expect(terminal.recentCommand == "cat")

        #expect(model.chooseOption(.newSavedCommand("cat")))
        #expect(model.query == "cat")
        #expect(model.results.map(\.target) == [.saveCommand("cat")])
    }
}
