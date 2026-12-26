import Foundation
import Testing
@testable import Beacon

@MainActor
struct UpdateLauncherTests {

    @Test func launcherShowsTheUpdateAfterTheFavorites() async throws {
        let fixture = try ReleaseFixture()
        defer { fixture.cleanUp() }
        try fixture.writeFeed(tag: "v1.5.0", assets: [("Beacon-v1.5.0.zip", "sha256:00")])
        let defaults = isolatedDefaults(named: #function)
        defaults.set([LauncherResultID.settings, "command:applications"], forKey: "launcherFavoriteIDs")
        let updater = fixture.makeUpdater(named: #function + ".updater")
        let model = LauncherModel(defaults: defaults, updater: updater)

        #expect(model.results.map(\.id) == [LauncherResultID.settings, "command:applications"])

        model.query = "check for updates"
        #expect(model.results.first?.id == LauncherResultID.update)
        #expect(model.results.first?.target == .checkForUpdates)
        #expect(!model.chooseOption(.toggleFavorite))

        model.runSelected()
        try await waitUntil { updater.release != nil }

        model.query = ""
        #expect(model.results.map(\.id) == [
            LauncherResultID.settings,
            "command:applications",
            LauncherResultID.update
        ])
        #expect(model.results.last?.title == "Beacon 1.5.0 is available")
        #expect(model.results.last?.subtitle == "Press Return to update and relaunch Beacon")
        #expect(model.results.last?.target == .update)
        model.selectResult(at: 2)
        #expect(!model.chooseOption(.toggleFavorite))
    }

    @Test func updateNoticeOnTheHomePageOpensTheChangelog() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set("1.4.0", forKey: "lastSeenVersion")
        let updater = Updater(defaults: defaults, currentVersion: "1.5.0")
        let workspace = WorkspaceSpy()
        let model = LauncherModel(defaults: defaults, updater: updater, workspace: workspace)
        var dismissCount = 0
        model.onDismiss = { dismissCount += 1 }
        #expect(model.isShowingUpdateNotice)

        model.openClipboardHistory()
        #expect(!model.isShowingUpdateNotice)
        model.goBack()
        #expect(model.isShowingUpdateNotice)

        model.openChangelog()
        #expect(workspace.openedURLs == [
            URL(string: "https://github.com/dhkey/Beacon/blob/v1.5.0/CHANGELOG.md")!
        ])
        #expect(dismissCount == 1)

        updater.markUpdateAsSeen()
        #expect(!model.isShowingUpdateNotice)
    }
}
