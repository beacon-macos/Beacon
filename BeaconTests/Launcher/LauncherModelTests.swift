import Foundation
import Testing
@testable import Beacon

struct LauncherModelTests {
    @Test @MainActor func removingDefaultFavoritePersistsAnEmptySelection() {
        let defaults = isolatedDefaults(named: #function)

        let model = LauncherModel(defaults: defaults)
        #expect(model.chooseOption(.toggleFavorite))
        #expect(model.results.isEmpty)

        let restoredModel = LauncherModel(defaults: defaults)
        #expect(restoredModel.results.isEmpty)
        #expect(restoredModel.favoriteIDs.isEmpty)
    }

    @Test @MainActor func favoriteOrderAndDeduplicationArePreserved() {
        let defaults = isolatedDefaults(named: #function)

        defaults.set(
            [LauncherResultID.applications, LauncherResultID.settings, LauncherResultID.applications, "missing"],
            forKey: FavoritesStore.key
        )

        let model = LauncherModel(defaults: defaults)

        #expect(model.favoriteIDs == [LauncherResultID.applications, LauncherResultID.settings, "missing"])
        #expect(model.results.map(\.id) == [LauncherResultID.applications, LauncherResultID.settings])
    }

    @Test @MainActor func selectedFavoriteCanBeReorderedAndRestored() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set(
            [LauncherResultID.settings, "missing", LauncherResultID.applications],
            forKey: FavoritesStore.key
        )

        let model = LauncherModel(defaults: defaults)
        model.moveFavoriteForSelection(by: 1)

        #expect(model.favoriteIDs == [LauncherResultID.applications, "missing", LauncherResultID.settings])
        #expect(model.results.map(\.id) == [LauncherResultID.applications, LauncherResultID.settings])
        #expect(model.selectedIndex == 1)
        #expect(model.results[model.selectedIndex].id == LauncherResultID.settings)

        let restoredModel = LauncherModel(defaults: defaults)
        #expect(restoredModel.favoriteIDs == model.favoriteIDs)
        #expect(restoredModel.results.map(\.id) == model.results.map(\.id))
    }

    @Test @MainActor func favoriteReorderingOnlyAppliesToTheDefaultFavoritesList() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set(
            [LauncherResultID.settings, LauncherResultID.applications],
            forKey: FavoritesStore.key
        )

        let model = LauncherModel(defaults: defaults)
        model.moveFavoriteForSelection(by: -1)
        #expect(model.favoriteIDs == [LauncherResultID.settings, LauncherResultID.applications])

        model.query = "settings"
        #expect(!model.canReorderFavoriteForSelection)
        model.moveFavoriteForSelection(by: 1)
        #expect(model.favoriteIDs == [LauncherResultID.settings, LauncherResultID.applications])
    }

    @Test @MainActor func searchedResultCanBeFavoritedAndRestored() {
        let defaults = isolatedDefaults(named: #function)

        let model = LauncherModel(defaults: defaults)
        model.query = "applications"
        #expect(model.results.first?.id == LauncherResultID.applications)
        #expect(model.chooseOption(.toggleFavorite))
        model.query = ""

        #expect(model.results.map(\.id) == [LauncherResultID.settings, LauncherResultID.applications])

        let restoredModel = LauncherModel(defaults: defaults)
        #expect(restoredModel.results.map(\.id) == [LauncherResultID.settings, LauncherResultID.applications])
    }

    @Test @MainActor func webSearchCannotBeFavorited() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set([], forKey: FavoritesStore.key)

        let model = LauncherModel(defaults: defaults)
        model.query = "a query with no matching command"

        #expect(model.results.map(\.id) == [LauncherResultID.webSearch])
        #expect(!model.chooseOption(.toggleFavorite))
        #expect(model.favoriteIDs.isEmpty)
    }

    @Test @MainActor func selectionIncludesSettingsButtonAndResetsForNewQueries() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.query = "applications"

        model.moveSelection(by: 100)
        #expect(model.isSettingsButtonSelected)
        #expect(model.selectedIndex == model.results.count - 1)

        model.moveSelection(by: -1)
        #expect(!model.isSettingsButtonSelected)
        #expect(model.selectedIndex == model.results.count - 1)

        model.moveSelection(by: -100)
        #expect(model.selectedIndex == 0)

        model.moveSelection(by: 1)
        #expect(model.selectedIndex == 1)

        model.query = "settings"
        #expect(!model.isSettingsButtonSelected)
        #expect(model.selectedIndex == 0)
        #expect(model.results.first?.id == LauncherResultID.settings)
    }

    @Test @MainActor func movingUpFromTheFirstResultSelectsTheSettingsButton() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.query = "a"
        #expect(model.results.count > 1)

        model.moveSelection(by: -1, wraps: false)
        #expect(!model.isSettingsButtonSelected)
        #expect(model.selectedIndex == 0)

        model.moveSelection(by: -1)
        #expect(model.isSettingsButtonSelected)

        model.moveSelection(by: -1)
        #expect(!model.isSettingsButtonSelected)
        #expect(model.selectedIndex == model.results.count - 1)
    }

    @Test @MainActor func movingUpWithoutResultsSelectsTheSettingsButton() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set([String](), forKey: FavoritesStore.key)
        let model = LauncherModel(defaults: defaults)
        #expect(model.results.isEmpty)

        model.moveSelection(by: -1)
        #expect(model.isSettingsButtonSelected)
    }

    @Test @MainActor func rewritingTheSameQueryKeepsTheSelection() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        model.query = "a"
        #expect(model.results.count > 1)

        model.moveSelection(by: 1)
        model.query = "a"
        #expect(model.selectedIndex == 1)

        model.query = "ap"
        #expect(model.selectedIndex == 0)
    }

    @Test @MainActor func runningSelectedSettingsButtonDismissesLauncherAndOpensSettings() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        var dismissalCount = 0
        var settingsOpenCount = 0
        model.onDismiss = { dismissalCount += 1 }
        model.onOpenSettings = { settingsOpenCount += 1 }

        model.moveSelection(by: 1)
        #expect(model.isSettingsButtonSelected)
        #expect(!model.chooseOption(.toggleFavorite))

        model.runSelected()

        #expect(dismissalCount == 1)
        #expect(settingsOpenCount == 1)
    }

    @Test @MainActor func runningSettingsDismissesLauncherAndOpensSettings() {
        let model = LauncherModel(defaults: isolatedDefaults(named: #function))
        var dismissalCount = 0
        var settingsOpenCount = 0
        model.onDismiss = { dismissalCount += 1 }
        model.onOpenSettings = { settingsOpenCount += 1 }

        model.runSelected()

        #expect(dismissalCount == 1)
        #expect(settingsOpenCount == 1)
    }

    @Test @MainActor func webSearchOpensInTheBrowser() {
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), workspace: workspace)
        model.query = "zebra crossing"
        #expect(model.results.last?.id == LauncherResultID.webSearch)

        model.runSelected()
        #expect(workspace.openedURLs == [URL(string: "https://www.google.com/search?q=zebra%20crossing")!])
    }
}
