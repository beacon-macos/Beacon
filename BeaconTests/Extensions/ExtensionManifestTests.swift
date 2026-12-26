import Foundation
import Testing
@testable import Beacon

struct ExtensionManifestTests {
    @Test func manifestValidationRejectsUnsafeIdentifiersAndScriptNames() throws {
        try ExtensionManifest.recentItems().validate()

        for invalidManifest: ExtensionManifest in [
            .recentItems(id: "../escape"),
            .recentItems(id: "Upper"),
            .recentItems(id: "-leading"),
            .recentItems(main: "../main.js"),
            .recentItems(main: "folder/main.js"),
            .recentItems(main: ".hidden.js"),
            .recentItems(main: "main.sh"),
            .recentItems(commands: []),
            .recentItems(commands: [.init(id: "has space", title: "Open Recent")])
        ] {
            #expect(throws: ExtensionError.self) { try invalidManifest.validate() }
        }
    }

    @Test func permissionToSendIsNewWhenAnUpdateAddsIt() {
        let sending = ExtensionPermissions(send: true)
        #expect(sending.added(to: ExtensionPermissions()) == [ExtensionPermissions.sendName])
        #expect(sending.added(to: sending).isEmpty)
    }

    @Test func settingsAndThePermissionToSendNeedEachOther() throws {
        try ExtensionManifest.live(settings: [.webhook]).validate()
        try ExtensionManifest.live(settings: []).validate()
        #expect(throws: ExtensionError.self) {
            try ExtensionManifest.live(settings: [.webhook], permissions: ExtensionPermissions()).validate()
        }
        #expect(throws: ExtensionError.self) {
            try ExtensionManifest.live(settings: [], permissions: ExtensionPermissions(send: true)).validate()
        }
        try ExtensionManifest.live(settings: [.webhook, .token]).validate()
        for settings: [ExtensionManifest.Setting] in [
            [.webhook, .webhook],
            [.token],
            [.webhook, .init(id: "token", title: "Token", type: .secret)],
            [.webhook, .init(id: "token", title: "Token", type: .secret, header: "Host")],
            [.webhook, .init(id: "token", title: "Token", type: .secret, header: "X: 1")],
            [.init(id: "webhook", title: "Webhook", type: .url, header: "X-Token")]
        ] {
            #expect(throws: ExtensionError.self) { try ExtensionManifest.live(settings: settings).validate() }
        }
    }

    @Test @MainActor func extensionsChooseHowLongLiveCommandsWait() throws {
        func delay(_ command: ExtensionManifest.Command) throws -> Duration {
            let manifest = ExtensionManifest.live(commands: [command])
            try manifest.validate()
            let installedExtension = InstalledExtension(manifest: manifest, directory: URL(filePath: "/"))
            return ExtensionCommandSession(command: command, installedExtension: installedExtension, icon: nil).liveDelay
        }
        #expect(try delay(.init(id: "run", title: "Run", live: true)) == .seconds(0.6))
        #expect(try delay(.init(id: "run", title: "Run", live: true, liveDelay: 1.5)) == .seconds(1.5))
        for command in [
            ExtensionManifest.Command(id: "run", title: "Run", live: true, liveDelay: 0),
            .init(id: "run", title: "Run", live: true, liveDelay: 60),
            .init(id: "run", title: "Run", liveDelay: 1)
        ] {
            #expect(throws: ExtensionError.self) { try delay(command) }
        }
    }
}
