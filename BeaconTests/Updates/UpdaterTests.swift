import Foundation
import Testing
@testable import Beacon

@MainActor
struct UpdaterTests {

    @Test func checkOffersOnlyNewerReleases() async throws {
        let fixture = try ReleaseFixture()
        defer { fixture.cleanUp() }
        try fixture.writeFeed(tag: "v1.5.0", assets: [("Beacon-v1.5.0.zip", "sha256:00")])

        let updater = fixture.makeUpdater()
        await updater.checkForUpdates()
        #expect(updater.release?.version == "1.5.0")
        #expect(updater.phase == .idle)
        #expect(updater.lastCheckDate != nil)
        #expect(updater.checkErrorMessage == nil)

        let current = fixture.makeUpdater(currentVersion: "1.5.0", named: #function + ".current")
        await current.checkForUpdates()
        #expect(current.release == nil)

        let offline = fixture.makeUpdater(
            feedURL: fixture.directory.appending(path: "missing.json"),
            named: #function + ".offline"
        )
        await offline.checkForUpdates()
        #expect(offline.release == nil)
        #expect(offline.checkErrorMessage != nil)
    }

    @Test func updateIsAnnouncedUntilItIsSeen() {
        let defaults = isolatedDefaults(named: #function)
        #expect(!Updater(defaults: defaults, currentVersion: "1.9.0").hasUnseenUpdate)
        #expect(!Updater(defaults: defaults, currentVersion: "1.9.0").hasUnseenUpdate)

        #expect(Updater(defaults: defaults, currentVersion: "1.10.0").hasUnseenUpdate)
        let updated = Updater(defaults: defaults, currentVersion: "1.10.0")
        #expect(updated.hasUnseenUpdate)
        updated.markUpdateAsSeen()
        #expect(!updated.hasUnseenUpdate)
        #expect(!Updater(defaults: defaults, currentVersion: "1.10.0").hasUnseenUpdate)

        #expect(!Updater(defaults: defaults, currentVersion: "1.9.0").hasUnseenUpdate)
        #expect(!Updater(defaults: defaults, currentVersion: "1.10.0").hasUnseenUpdate)
    }

    @Test func updateFromAVersionWithoutTheNoticeIsAnnounced() {
        let defaults = isolatedDefaults(named: #function)
        defaults.set(Date.now, forKey: "lastUpdateCheckDate")
        let updater = Updater(defaults: defaults, currentVersion: "1.15.0")
        #expect(updater.hasUnseenUpdate)
        updater.markUpdateAsSeen()
        #expect(!Updater(defaults: defaults, currentVersion: "1.15.0").hasUnseenUpdate)
    }
}
