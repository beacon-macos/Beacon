import Foundation
import Testing
@testable import Beacon

/// Each test runs a real shell, so they take turns.
@MainActor
@Suite(.serialized)
struct TerminalPageTests {
    @Test func greaterThanSignOpensTheTerminalAndTypesTheCommand() async throws {
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        defer { terminal.hangUp() }
        model.query = ">"
        model.openTerminalIfRequested()
        #expect(model.isShowingTerminal)
        #expect(model.query.isEmpty)
        #expect(terminal.isRunning)
        try await terminal.waitForPrompt()

        model.goBack()
        #expect(!model.isShowingTerminal)
        model.query = "> echo typed"
        model.openTerminalIfRequested()
        #expect(model.isShowingTerminal)
        // It is only typed, and the person decides whether to run it.
        try await waitUntil { terminal.text == "$ echo typed" }
    }

    @Test func aCommandTypedBeforeTheShellIsReadyIsNotLost() async throws {
        let terminal = TerminalSession.isolated(settings: "sleep 0.5")
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        defer { terminal.hangUp() }
        model.openTerminal(with: "echo early")
        try await waitUntil { terminal.text.hasSuffix("$ echo early") }
        terminal.send("\r")
        try await waitUntil { terminal.text.hasSuffix("$ echo early\nearly\n$") }
    }

    @Test func terminalResultOpensThePageAndCanBeAFavorite() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set([LauncherResultID.terminal], forKey: FavoritesStore.key)
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: defaults, terminal: terminal)
        defer { terminal.hangUp() }
        #expect(model.results.map(\.id) == [LauncherResultID.terminal])
        model.runSelected()
        #expect(model.isShowingTerminal)
    }

    @Test func theShellStaysTheSameWhileTheLauncherIsHiddenOrShowsOtherResults() async throws {
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        defer { terminal.hangUp() }
        model.openTerminal()
        try await terminal.run("NAME=kept")
        model.prepareForPresentation()
        #expect(model.isShowingTerminal)

        model.goBack()
        model.prepareForPresentation()
        #expect(!model.isShowingTerminal)
        model.openTerminal()
        try await terminal.run("echo $NAME")
        #expect(terminal.text.hasSuffix("\nkept\n$"))
    }

    @Test func exitLeavesThePage() async throws {
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        model.openTerminal()
        try await terminal.waitForPrompt()
        terminal.send("exit\r")
        try await waitUntil { !model.isShowingTerminal }
        #expect(model.errorMessage == nil)
        #expect(!terminal.isRunning)
    }

    @Test func aShellThatDoesNotStartIsExplained() async throws {
        let terminal = TerminalSession.isolated(shell: "/usr/bin/false")
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        model.openTerminal()
        try await waitUntil { model.errorMessage != nil }
        #expect(!model.isShowingTerminal)
    }

    @Test func optionsStopAProgramOrLeaveItRunning() async throws {
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), terminal: terminal)
        defer { terminal.hangUp() }
        model.openTerminal()
        try await terminal.waitForPrompt()
        terminal.send("/usr/bin/vim -u NONE\r")
        try await waitUntil { terminal.programName == "vim" }

        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == [
            "Back to All Results", "Save Command…", "Open “~” in Terminal", "Stop “vim”"
        ])
        model.closeOptions()
        #expect(model.chooseOption(.leaveTerminal))
        #expect(!model.isShowingTerminal)
        #expect(terminal.isRunningProgram)

        // Vim must not take the command for its own keys.
        model.openTerminal(with: "ZZ")
        #expect(model.chooseOption(.stopTerminalProgram))
        try await waitUntil { !terminal.isRunningProgram }
        #expect(model.isShowingTerminal)
    }

    @Test func optionsOpenTheDirectoryAndClearTheOutput() async throws {
        let workspace = WorkspaceSpy()
        let terminal = TerminalSession.isolated()
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function), terminal: terminal, workspace: workspace
        )
        defer { terminal.hangUp() }
        model.openTerminal()
        try await terminal.run("cd /usr")
        try await waitUntil { terminal.directoryName == "usr" }

        #expect(model.chooseOption(.openFolder(terminal.directory, application: "com.apple.Terminal")))
        #expect(workspace.openedURLs.map(\.path) == ["/usr"])
        #expect(model.chooseOption(.clearTerminal))
        try await waitUntil { terminal.text == "$" }
    }
}
