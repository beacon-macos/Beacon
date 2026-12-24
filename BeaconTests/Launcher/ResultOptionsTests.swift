import AppKit
import Testing
@testable import Beacon

@MainActor
struct ResultOptionsTests {
    private static let zed = URL(filePath: "/Applications/Zed.app")

    @Test func optionsDependOnTheResult() async throws {
        let model = try await launcher(named: #function)

        #expect(optionTitles(of: model) == ["Remove from Favorites"])
        model.query = "zed"
        #expect(optionTitles(of: model) == ["Add to Favorites", "Show in Finder", "Copy Path", "Move to Trash"])
        model.query = "a query with no matching command"
        #expect(optionTitles(of: model) == ["Copy Link"])
        model.query = "check for updates"
        #expect(!model.hasOptionsForSelection)
        #expect(optionTitles(of: model) == nil)
    }

    @Test func arrowsAndReturnWorkOnTheOptionsWhileTheyAreShown() async throws {
        let workspace = WorkspaceSpy()
        let model = try await launcher(named: #function, workspace: workspace)
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }
        model.query = "zed"

        model.toggleOptions()
        model.moveSelection(by: -1)
        #expect(model.optionsMenu?.selectedIndex == 0)
        model.moveSelection(by: 1)
        #expect(model.optionsMenu?.selectedIndex == 1)
        #expect(model.selectedIndex == 0)

        model.runSelected()
        #expect(model.optionsMenu == nil)
        #expect(workspace.shownURLs == [Self.zed])
        #expect(workspace.openedApplications.isEmpty)
        #expect(dismissalCount == 1)
    }

    @Test func goingBackTypingAndPresentingCloseTheOptions() async throws {
        let model = try await launcher(named: #function)
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }

        model.toggleOptions()
        model.goBack()
        #expect(model.optionsMenu == nil)
        #expect(dismissalCount == 0)

        model.toggleOptions()
        model.toggleOptions()
        #expect(model.optionsMenu == nil)

        model.toggleOptions()
        model.query = "z"
        #expect(model.optionsMenu == nil)

        model.toggleOptions()
        #expect(model.optionsMenu != nil)
        model.prepareForPresentation()
        #expect(model.optionsMenu == nil)
    }

    @Test func movingAnApplicationToTheTrashAsksFirst() async throws {
        let workspace = WorkspaceSpy()
        let model = try await launcher(named: #function, workspace: workspace)
        model.query = "zed"

        #expect(model.chooseOption(.moveToTrash(Self.zed)))
        #expect(model.optionsMenu?.isConfirming == true)
        model.moveSelection(by: -1)
        model.moveSelection(by: 1)
        #expect(model.optionsMenu?.isConfirming == false)

        model.runSelected()
        #expect(model.optionsMenu?.isConfirming == true)
        #expect(workspace.trashedURLs.isEmpty)
        model.runSelected()
        #expect(model.optionsMenu == nil)
        try await waitUntil { model.applications.applications.isEmpty }
        #expect(workspace.trashedURLs == [Self.zed])
        #expect(!model.results.contains { $0.title == "Zed" })
    }

    @Test func failureToMoveAnApplicationToTheTrashIsShown() async throws {
        let workspace = WorkspaceSpy()
        workspace.trashError = CocoaError(.fileWriteNoPermission)
        let model = try await launcher(named: #function, workspace: workspace)
        model.query = "zed"

        #expect(model.chooseOption(.moveToTrash(Self.zed)))
        model.runSelected()
        try await waitUntil { model.errorMessage != nil }
        #expect(model.results.first?.title == "Zed")

        model.query = "ze"
        #expect(model.errorMessage == nil)
    }

    @Test func systemApplicationsAndBeaconCannotBeMovedToTheTrash() throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = folder.appending(path: "Calculator.app")
        let calculator = URL(filePath: "/System/Applications/Calculator.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: calculator)

        #expect(ApplicationResults.canMoveToTrash(Self.zed))
        #expect(!ApplicationResults.canMoveToTrash(calculator))
        #expect(!ApplicationResults.canMoveToTrash(link))
        #expect(!ApplicationResults.canMoveToTrash(Self.zed, beaconURL: Self.zed))
    }

    // MARK: - Helpers

    private func launcher(named name: String, workspace: Workspace = WorkspaceSpy()) async throws -> LauncherModel {
        let zed = Self.zed
        let applications = ApplicationIndex(
            discoverApplications: { [InstalledApplication(url: zed)] },
            loadIcon: { _ in NSImage() }
        )
        applications.refresh()
        try await waitUntil { applications.applications.first?.icon != nil }
        return LauncherModel(
            defaults: isolatedDefaults(named: name),
            applications: applications,
            workspace: workspace
        )
    }

    /// Opens the options, reads them, and closes them again.
    private func optionTitles(of model: LauncherModel) -> [String]? {
        model.toggleOptions()
        defer { model.closeOptions() }
        return model.optionsMenu?.options.map(\.title)
    }
}
