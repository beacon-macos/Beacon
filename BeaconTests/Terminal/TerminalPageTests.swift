import Foundation
import Testing
@testable import Beacon

@MainActor
struct TerminalPageTests {
    @Test func greaterThanSignOpensTheTerminalWithTheCommand() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.query = ">"
        model.openTerminalIfRequested()
        #expect(model.isShowingTerminal)
        #expect(model.query.isEmpty)

        // On the page itself it is a part of the command.
        model.query = "> file"
        model.openTerminalIfRequested()
        #expect(model.query == "> file")

        model.goBack()
        #expect(!model.isShowingTerminal)
        model.query = "> git status"
        model.openTerminalIfRequested()
        #expect(model.isShowingTerminal)
        #expect(model.query == "git status")
        #expect(model.terminal.entries.isEmpty)
    }

    @Test func terminalResultOpensThePageAndCanBeAFavorite() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set([LauncherResultID.terminal], forKey: FavoritesStore.key)
        let model = LauncherModel(defaults: defaults)
        #expect(model.results.map(\.id) == [LauncherResultID.terminal])
        model.runSelected()
        #expect(model.isShowingTerminal)
        model.runSelected()
        #expect(model.terminal.entries.isEmpty)
    }

    @Test func returnRunsTheCommandAndItsOutputSurvivesHidingTheLauncher() async throws {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.openTerminal(with: "echo hello")
        model.runSelected()
        #expect(model.query.isEmpty)
        #expect(model.terminal.isRunning)

        model.query = "echo next"
        // Hiding and showing the launcher returns to the same page and the typed command.
        model.prepareForPresentation()
        #expect(model.isShowingTerminal)
        #expect(model.query == "echo next")
        try await waitUntil { model.terminal.entries.first?.output.text == "hello\n" && !model.terminal.isRunning }

        model.goBack()
        model.prepareForPresentation()
        #expect(!model.isShowingTerminal)
        model.openTerminal()
        #expect(model.terminal.entries.count == 1)
        model.moveSelection(by: -1)
        #expect(model.query == "echo hello")
        model.moveSelection(by: 1)
        #expect(model.query.isEmpty)
        #expect(!model.isSettingsButtonSelected)
    }

    @Test func returnAnswersTheRunningCommand() async throws {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.openTerminal(with: "read answer; echo \"got $answer\"")
        model.runSelected()
        model.query = "yes"
        model.runSelected()
        #expect(model.query.isEmpty)
        try await waitUntil { !model.terminal.isRunning }
        #expect(model.terminal.entries.first?.output.text.hasSuffix("got yes\n") == true)
        #expect(model.terminal.history.commands.count == 1)
    }

    @Test func optionsStopOrLeaveARunningProgram() async throws {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.openTerminal(with: "/usr/bin/vim -u NONE")
        model.runSelected()
        try await waitUntil { model.isTerminalInteractive }

        #expect(model.chooseOption(.leaveTerminal))
        #expect(!model.isShowingTerminal)
        #expect(model.terminal.isRunning)

        model.openTerminal()
        #expect(model.isTerminalInteractive)
        #expect(model.chooseOption(.stopTerminalCommand))
        try await waitUntil { !model.terminal.isRunning }
        #expect(!model.isTerminalInteractive)
    }

    @Test func interruptClearsTheTypedCommandWhenNothingRuns() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.openTerminal(with: "rm -rf")
        model.interruptTerminal()
        #expect(model.query.isEmpty)
        #expect(model.isShowingTerminal)
    }

    @Test func optionsOpenTheDirectoryInTerminalAndDeleteTheHistory() async throws {
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), workspace: workspace)
        model.openTerminal(with: "cd /usr && echo done")
        model.runSelected()
        try await waitUntil { model.terminal.entries.first?.output.text == "done\n" && !model.terminal.isRunning }

        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == [
            "Copy Last Output", "Open “usr” in Terminal", "Clear Output", "Delete Command History"
        ])
        model.closeOptions()

        #expect(model.chooseOption(.openFolder(model.terminal.directory, application: "com.apple.Terminal")))
        #expect(workspace.openedURLs.map(\.path) == ["/usr"])

        #expect(model.chooseOption(.clearTerminal))
        #expect(model.terminal.entries.isEmpty)

        #expect(model.chooseOption(.deleteCommandHistory))
        #expect(!model.terminal.history.commands.isEmpty)
        model.runSelected()
        #expect(model.terminal.history.commands.isEmpty)
    }
}
