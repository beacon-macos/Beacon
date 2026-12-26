import Foundation
import Testing
@testable import Beacon

@MainActor
struct ExtensionSettingsTests {
    private static let address = "https://hook.example.com/secret"

    private let sandbox: ExtensionSandbox

    init() throws {
        sandbox = try ExtensionSandbox()
    }

    @Test func valuesMustFitTheirSetting() {
        #expect(ExtensionSettings.value(from: " \(Self.address)\n", for: .url) == Self.address)
        for text in ["", "hello", "http://hook.example.com/a", "https://localhost/a", "https://me:pw@example.com/a"] {
            #expect(ExtensionSettings.value(from: text, for: .url) == nil)
        }
        #expect(ExtensionSettings.value(from: " Bearer s3cret\n", for: .secret) == "Bearer s3cret")
        for text in ["", " ", "a\nX-Other: b", "ключ", String(repeating: "a", count: 513)] {
            #expect(ExtensionSettings.value(from: text, for: .secret) == nil)
        }
    }

    @Test func valuesAreSavedForThePersonOnlyUntilTheExtensionIsUninstalled() throws {
        let manager = try sandbox.installedManager(.live(settings: [.webhook]))
        let installedExtension = try #require(manager.installedExtension(withID: "test"))
        try manager.settings.setValue(Self.address, of: "webhook", ofExtension: "test")

        let directory = sandbox.settingsDirectory
        #expect(ExtensionSettings(directory: directory).values(for: installedExtension) == ["webhook": Self.address])
        let file = directory.appending(path: "test.json")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)

        manager.uninstall("test")
        #expect(manager.settings.values(for: installedExtension).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func commandsOpenTheSettingsUntilTheyAreComplete() throws {
        let manager = try sandbox.installedManager(.live(settings: [.webhook]))
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        var openedSettings: [String] = []
        model.onOpenExtensionSettings = { openedSettings.append($0) }

        model.runExtensionCommand(extensionID: "test", commandID: "run")
        #expect(openedSettings == ["test"])
        #expect(model.commandSession == nil)

        try manager.settings.setValue(Self.address, of: "webhook", ofExtension: "test")
        model.runExtensionCommand(extensionID: "test", commandID: "run")
        #expect(openedSettings == ["test"])
        #expect(model.commandSession?.title == "Run Live")

        model.goBack()
        model.query = "run live"
        try #require(model.selectedResult?.isExtensionCommand == true)
        #expect(model.chooseOption(.openExtensionSettings(id: "test")))
        #expect(openedSettings == ["test", "test"])
    }

    @Test func settingsWindowSavesAndRemovesValues() throws {
        let manager = try sandbox.installedManager(.live(settings: [.webhook, .token]))
        let model = try SettingsModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        model.open(.extensions)
        #expect(model.controls == [.manageExtensions, .extensionSettings(id: "test")])
        model.activate(.extensionSettings(id: "test"))
        #expect(model.openExtension?.id == "test")
        #expect(model.selectedControl == .extensionSetting(id: "webhook"))

        model.type("http://hook.example.com/secret", of: "webhook")
        model.activateSelectedControl()
        #expect(model.savedValue(of: "webhook") == nil)
        #expect(model.settingErrors["webhook"] != nil)
        model.type(Self.address, of: "webhook")
        #expect(model.settingErrors.isEmpty)
        model.activateSelectedControl()
        #expect(model.savedValue(of: "webhook") == Self.address)
        #expect(model.typedValue(of: "webhook").isEmpty)

        #expect(model.selectedControl == .extensionSetting(id: "token"))
        model.type("s3cret", of: "token")
        model.activateSelectedControl()
        #expect(model.savedValue(of: "token") == "s3cret")
        #expect(model.selectedControl == .extensionSetting(id: "token"))

        model.activate(.removeExtensionSetting(id: "webhook"))
        #expect(model.savedValue(of: "webhook") == nil)
        #expect(model.savedValue(of: "token") == "s3cret")

        #expect(model.goBack())
        #expect(model.openExtension == nil)
        #expect(model.selectedControl == .extensionSettings(id: "test"))
        #expect(!model.goBack())
    }

    @Test func extensionsWithNothingToSetHaveNoPage() throws {
        let command = ExtensionManifest.Command(id: "run", title: "Run Live", live: false)
        let manager = try sandbox.installedManager(.live(commands: [command]))
        let model = try SettingsModel(defaults: isolatedDefaults(named: #function), extensions: manager)
        model.openSettings(ofExtension: "test")
        #expect(model.openExtension == nil)
        #expect(model.selectedControl == nil)
        #expect(model.controls == [.manageExtensions])
    }
}
