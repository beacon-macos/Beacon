import Foundation
import Observation
import Testing
@testable import Beacon

@MainActor
struct ExtensionsPageTests {
    private let sandbox: ExtensionSandbox

    init() throws {
        sandbox = try ExtensionSandbox()
    }

    @Test func extensionsPageInstallsUpdatesAndUninstallsTheSelectedExtension() async throws {
        try sandbox.publish(.recentItems())
        let manager = sandbox.makeManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }

        model.query = "manage extensions"
        try #require(model.results.first?.id == LauncherResultID.extensions)
        model.runSelected()
        #expect(model.isShowingExtensions)
        #expect(model.query.isEmpty)
        try await waitUntil { !model.results.isEmpty }

        #expect(model.results.map(\.title) == ["Test Extension"])
        #expect(model.selectedExtensionListing?.isInstalled == false)
        #expect(!model.chooseOption(.toggleFavorite))
        #expect(!model.canReorderFavoriteForSelection)
        #expect(!model.uninstallSelectedExtension())

        model.runSelected()
        #expect(model.listingIDShowingPermissions == "test")
        #expect(manager.busyExtensionIDs.isEmpty)
        var resultsChange = observeChange(of: model)
        model.runSelected()
        #expect(model.listingIDShowingPermissions == nil)
        try await waitUntil { model.selectedExtensionListing?.isInstalled == true }
        #expect(manager.installed.map(\.id) == ["test"])
        #expect(resultsChange.didChange)

        try sandbox.publish(.recentItems(version: "1.1.0"))
        model.refreshExtensionCatalog()
        try await waitUntil { manager.isUpdateAvailable(for: "test") }
        resultsChange = observeChange(of: model)
        model.runSelected()
        try await waitUntil { model.selectedExtensionListing?.version == "1.1.0" }
        #expect(!manager.isUpdateAvailable(for: "test"))
        #expect(resultsChange.didChange)

        #expect(model.uninstallSelectedExtension())
        #expect(manager.installed.isEmpty)
        #expect(model.selectedExtensionListing?.isInstalled == false)

        model.goBack()
        #expect(!model.isShowingExtensions)
        #expect(dismissalCount == 0)
        #expect(model.results.first?.id == LauncherResultID.settings)

        model.goBack()
        #expect(dismissalCount == 1)
    }

    @Test func permissionsOfTheSelectedExtensionCanBeShownAndHidden() throws {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: try sandbox.installedManager())

        model.presentExtensions()
        #expect(model.listingIDShowingPermissions == nil)
        model.moveExtensionButtonSelection(by: 1)
        model.runSelected()
        #expect(model.listingIDShowingPermissions == "test")
        #expect(model.selectedExtensionButton == .permissions)
        model.runSelected()
        #expect(model.listingIDShowingPermissions == nil)

        model.runSelected()
        model.goBack()
        #expect(model.listingIDShowingPermissions == nil)
        #expect(model.isShowingExtensions)
        model.goBack()
        #expect(!model.isShowingExtensions)
    }

    @Test func arrowsMoveThroughTheButtonsOfTheSelectedExtension() throws {
        let manager = try sandbox.installedManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        #expect(!model.moveExtensionButtonSelection(by: 1))

        model.presentExtensions()
        #expect(!model.moveExtensionButtonSelection(by: -1))
        #expect(model.moveExtensionButtonSelection(by: 1))
        #expect(model.selectedExtensionButton == .permissions)
        #expect(model.moveExtensionButtonSelection(by: 1))
        #expect(model.selectedExtensionButton == .uninstall)
        #expect(model.moveExtensionButtonSelection(by: 1))
        #expect(model.selectedExtensionButton == .uninstall)
        #expect(model.moveExtensionButtonSelection(by: -1))
        #expect(model.moveExtensionButtonSelection(by: -1))
        #expect(model.selectedExtensionButton == nil)

        model.moveExtensionButtonSelection(by: 1)
        model.moveSelection(by: 1)
        #expect(model.selectedExtensionButton == nil)
        #expect(!model.moveExtensionButtonSelection(by: 1))

        model.selectResult(at: 0)
        model.moveExtensionButtonSelection(by: 1)
        model.query = "test"
        #expect(model.selectedExtensionButton == nil)

        model.moveExtensionButtonSelection(by: 2)
        model.runSelected()
        #expect(manager.installed.isEmpty)
        #expect(model.selectedExtensionButton == nil)
    }

    @Test func buttonSelectionDoesNotMoveToAnotherExtension() async throws {
        try sandbox.publish(.recentItems(id: "other"))
        let manager = try sandbox.installedManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)

        model.openExtensions()
        model.moveExtensionButtonSelection(by: 1)
        #expect(model.selectedExtensionButton == .permissions)
        try await waitUntil { model.results.count == 2 }
        #expect(model.selectedExtensionListing?.id == "other")
        #expect(model.selectedExtensionButton == nil)
    }

    @Test func updatesThatAskForMoreWaitForAConfirmation() async throws {
        let manager = try sandbox.installedManager()
        var permissions = ExtensionPermissions.recentItems
        permissions.hosts.append("example.org")
        try sandbox.publish(.recentItems(version: "1.1.0", permissions: permissions))
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        model.openExtensions()
        try await waitUntil { model.selectedExtensionListing?.addedPermissions == ["example.org"] }

        model.runSelected()
        #expect(model.listingIDShowingPermissions == "test")
        model.goBack()
        model.runSelected()
        #expect(manager.busyExtensionIDs.isEmpty)
        #expect(manager.installedExtension(withID: "test")?.manifest.version == "1.0.0")

        model.moveExtensionButtonSelection(by: 1)
        model.moveExtensionButtonSelection(by: 1)
        #expect(model.selectedExtensionButton == .uninstall)
        model.moveExtensionButtonSelection(by: 1)
        #expect(model.selectedExtensionButton == .install)

        model.runSelected()
        try await waitUntil { manager.installedExtension(withID: "test")?.manifest.version == "1.1.0" }
        #expect(model.listingIDShowingPermissions == nil)
        #expect(model.selectedExtensionButton == nil)
    }

    @Test func presentingTheLauncherClosesTheExtensionsPage() throws {
        let manager = try sandbox.installedManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        var presentationCount = 0
        model.onPresent = {
            presentationCount += 1
            model.prepareForPresentation()
        }

        model.presentExtensions()
        #expect(presentationCount == 1)
        #expect(model.isShowingExtensions)
        #expect(model.results.map(\.title) == ["Test Extension"])

        model.prepareForPresentation()
        #expect(!model.isShowingExtensions)
    }

    @Test func commandsAndListingsOfferToUninstallTheirExtension() throws {
        let manager = try sandbox.installedManager()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)

        model.query = "open recent"
        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == ["Add to Favorites", "Uninstall Extension"])
        model.closeOptions()

        model.openExtensions()
        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == ["Show Permissions", "Uninstall Extension"])
        model.runSelected()
        #expect(model.listingIDShowingPermissions == "test")

        #expect(model.chooseOption(.uninstallExtension(id: "test")))
        #expect(manager.installed.isEmpty)
        #expect(model.results.isEmpty)
    }

    // MARK: - Helpers

    private func observeChange(of model: LauncherModel) -> ChangeFlag {
        let flag = ChangeFlag()
        withObservationTracking {
            _ = model.results
        } onChange: {
            MainActor.assumeIsolated { flag.didChange = true }
        }
        return flag
    }
}

@MainActor
private final class ChangeFlag {
    var didChange = false
}
