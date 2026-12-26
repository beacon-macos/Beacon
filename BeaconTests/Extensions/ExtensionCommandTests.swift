import Foundation
import Testing
@testable import Beacon

@MainActor
struct ExtensionCommandTests {
    private let sandbox: ExtensionSandbox

    init() throws {
        sandbox = try ExtensionSandbox()
    }

    @Test func extensionCommandShowsSearchableItemsAndReturnsToResults() async throws {
        let manager = try sandbox.installedManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }

        model.query = "open recent"
        // Running anything other than the extension command would open the web search in a browser.
        try #require(model.results.first?.id == "extension:test:open-recent")
        #expect(model.results.first?.subtitle == "Test Extension")
        #expect(model.results.first?.isExtensionCommand == true)

        model.runSelected()
        #expect(model.commandSession?.title == "Open Recent")
        #expect(model.commandSession?.placeholder == "Search recent items")
        #expect(model.query.isEmpty)
        try await waitUntilLoaded(model)

        #expect(model.results.map(\.title) == ["Alpha", "Beta"])
        #expect(!model.results.contains { $0.isExtensionCommand })
        #expect(!model.chooseOption(.toggleFavorite))
        #expect(!model.canReorderFavoriteForSelection)

        model.query = "beta"
        #expect(model.results.map(\.title) == ["Beta"])

        model.goBack()
        #expect(model.commandSession == nil)
        #expect(model.query.isEmpty)
        #expect(dismissalCount == 0)

        model.goBack()
        #expect(dismissalCount == 1)
    }

    @Test func itemsListTheOptionsOfTheirExtensionFirst() async throws {
        let manager = try sandbox.installedManager(script: """
            beacon.registerCommand("open-recent", () => [
              {
                title: "Alpha",
                action: { type: "open", target: "/tmp/alpha", application: "com.example.editor" },
                options: [
                  { title: "Open on Example", icon: { symbol: "globe" }, action: { type: "open", target: "https://example.com/alpha" } },
                ],
              },
              { title: "Beta", action: { type: "open", target: "https://example.com/beta" } },
            ]);
            """)
        let workspace = WorkspaceSpy()
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            extensions: manager,
            workspace: workspace
        )
        model.runExtensionCommand(extensionID: "test", commandID: "open-recent")
        try await waitUntilLoaded(model)

        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == ["Open on Example", "Show in Finder", "Copy Path"])
        #expect(model.optionsMenu?.options.first?.symbolName == "globe")
        model.runSelected()
        #expect(workspace.openedURLs == [URL(string: "https://example.com/alpha")!])

        model.moveSelection(by: 1)
        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == ["Copy Link"])
    }

    @Test func failingExtensionCommandShowsItsError() async throws {
        let manager = try sandbox.installedManager(script: """
            beacon.registerCommand("open-recent", () => { throw new Error("no recent items"); });
            """)
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)

        model.runExtensionCommand(extensionID: "test", commandID: "open-recent")
        try await waitUntilLoaded(model)

        #expect(model.results.isEmpty)
        #expect(model.commandSession?.errorMessage?.contains("no recent items") == true)

        model.prepareForPresentation()
        #expect(model.commandSession == nil)
    }

    @Test func uninstallingAnExtensionRemovesItsCommands() throws {
        let manager = try sandbox.installedManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)

        model.query = "open recent"
        #expect(model.results.contains { $0.id == "extension:test:open-recent" })

        manager.uninstall("test")
        #expect(!model.results.contains { $0.id == "extension:test:open-recent" })
    }

    // MARK: - Helpers

    private func waitUntilLoaded(_ model: LauncherModel) async throws {
        try await waitUntil { model.commandSession?.isLoading == false }
    }
}
