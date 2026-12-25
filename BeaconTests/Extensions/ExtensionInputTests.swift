import AppKit
import Testing
@testable import Beacon

/// Live commands, copying and pasting, and requests to the addresses in the settings of an extension.
@Suite(.serialized)
struct ExtensionInputTests {

    private static let address = "https://hook.example.com/secret"

    // MARK: - Requests

    @Test func scriptsPostJSONAndReadTheResponse() throws {
        let sender = ExtensionSender { body, settingID in
            let text = settingID + String(decoding: body, as: UTF8.self)
            return .init(status: 201, headers: ["x-kind": "echo"], text: text)
        }
        let items = try run(query: "Hi", permissions: ExtensionPermissions(send: true), sender: sender)
        #expect(items.map(\.title) == [#"201 echo webhook{"query":"Hi"}"#])
    }

    @Test func requestsNeedThePermission() {
        let sender = ExtensionSender { _, _ in .init(status: 200, text: "") }
        #expect(throws: ExtensionError.self) {
            try run(query: "Hi", permissions: ExtensionPermissions(), sender: sender)
        }
        #expect(throws: ExtensionError.self) {
            try run(query: "Hi", permissions: ExtensionPermissions(send: true), sender: nil)
        }
    }

    @Test(.timeLimit(.minutes(1))) func slowRequestsAreStopped() {
        let sender = ExtensionSender { _, _ in
            try await Task.sleep(for: .seconds(600))
            return .init(status: 200, text: "")
        }
        #expect(throws: ExtensionError.self) {
            try run(
                query: "Hi",
                permissions: ExtensionPermissions(send: true),
                sender: sender,
                limits: ExtensionRuntime.Limits(requestSeconds: 0.1)
            )
        }
    }

    @Test func requestsGoOnlyToTheAddressOfTheSettingAndHaveTheSecret() async throws {
        let sender = ExtensionSender.posting(
            with: [Self.setting, Self.secret],
            values: ["webhook": Self.address, "token": "s3cret"],
            session: StubProtocol.session { request in
                #expect(request.httpMethod == "POST")
                #expect(request.url?.absoluteString == Self.address)
                #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
                #expect(request.value(forHTTPHeaderField: "X-Token") == "s3cret")
                return (422, ["X-Kind": "Echo"], "Hi!")
            }
        )
        #expect(try await sender.send(Data("{}".utf8), "webhook")
            == .init(status: 422, headers: ["x-kind": "Echo"], text: "Hi!"))
        for settingID in ["token", "other"] {
            await #expect(throws: ExtensionError.self) { try await sender.send(Data("{}".utf8), settingID) }
        }
    }

    @Test func secretsStayWithTheirServerAfterARedirect() {
        let redirection = ExtensionSender.Redirection(secretHeaders: ["X-Token"])
        func secret(afterRedirectTo target: String) -> String? {
            var request = URLRequest(url: URL(string: target)!)
            request.setValue("s3cret", forHTTPHeaderField: "X-Token")
            return redirection.request(request, redirectedFrom: URL(string: Self.address))
                .value(forHTTPHeaderField: "X-Token")
        }
        #expect(secret(afterRedirectTo: "https://hook.example.com/next") == "s3cret")
        #expect(secret(afterRedirectTo: "https://elsewhere.example.org/") == nil)
    }

    @Test func permissionToSendIsNewWhenAnUpdateAddsIt() {
        let sending = ExtensionPermissions(send: true)
        #expect(sending.added(to: ExtensionPermissions()) == [ExtensionPermissions.sendName])
        #expect(sending.added(to: sending).isEmpty)
    }

    // MARK: - Settings

    @Test func settingsAndThePermissionToSendNeedEachOther() throws {
        let setting = Self.setting
        try manifest(settings: [setting]).validate()
        try manifest(settings: []).validate()
        #expect(throws: ExtensionError.self) {
            try manifest(settings: [setting], permissions: ExtensionPermissions()).validate()
        }
        #expect(throws: ExtensionError.self) {
            try manifest(settings: [], permissions: ExtensionPermissions(send: true)).validate()
        }
        try manifest(settings: [setting, Self.secret]).validate()
        for settings in [
            [setting, setting],
            [Self.secret],
            [setting, .init(id: "token", title: "Token", type: .secret)],
            [setting, .init(id: "token", title: "Token", type: .secret, header: "Host")],
            [setting, .init(id: "token", title: "Token", type: .secret, header: "X: 1")],
            [.init(id: "webhook", title: "Webhook", type: .url, header: "X-Token")]
        ] {
            #expect(throws: ExtensionError.self) { try manifest(settings: settings).validate() }
        }
    }

    @Test @MainActor func valuesMustFitTheirSetting() {
        #expect(ExtensionSettings.value(from: " \(Self.address)\n", for: .url) == Self.address)
        for text in ["", "hello", "http://hook.example.com/a", "https://localhost/a", "https://me:pw@example.com/a"] {
            #expect(ExtensionSettings.value(from: text, for: .url) == nil)
        }
        #expect(ExtensionSettings.value(from: " Bearer s3cret\n", for: .secret) == "Bearer s3cret")
        for text in ["", " ", "a\nX-Other: b", "ключ", String(repeating: "a", count: 513)] {
            #expect(ExtensionSettings.value(from: text, for: .secret) == nil)
        }
    }

    @Test @MainActor func valuesAreSavedForThePersonOnlyUntilTheExtensionIsUninstalled() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = try manager(in: root, settings: [Self.setting])
        let installedExtension = try #require(manager.installedExtension(withID: "test"))
        try manager.settings.setValue(Self.address, of: "webhook", ofExtension: "test")

        let directory = root.appending(path: "ExtensionSettings")
        #expect(ExtensionSettings(directory: directory).values(for: installedExtension) == ["webhook": Self.address])
        let file = directory.appending(path: "test.json")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)

        manager.uninstall("test")
        #expect(manager.settings.values(for: installedExtension).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test @MainActor func commandsOpenTheSettingsUntilTheyAreComplete() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = try manager(in: root, settings: [Self.setting])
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

    @Test @MainActor func settingsWindowSavesAndRemovesValues() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = try manager(in: root, settings: [Self.setting, Self.secret])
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

    @Test @MainActor func extensionsWithNothingToSetHaveNoPage() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try SettingsModel(defaults: isolatedDefaults(named: #function), extensions: try manager(in: root, isLive: false))
        model.openSettings(ofExtension: "test")
        #expect(model.openExtension == nil)
        #expect(model.selectedControl == nil)
        #expect(model.controls == [.manageExtensions])
    }

    // MARK: - Launcher

    @Test @MainActor func extensionsChooseHowLongLiveCommandsWait() throws {
        func delay(_ command: ExtensionManifest.Command) throws -> Duration {
            let manifest = manifest(commands: [command])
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

    @Test @MainActor func liveCommandRunsForTheLatestTextAndCopiesItsResult() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let clipboardHistory = ClipboardHistory(defaults: isolatedDefaults(named: #function + ".clipboard"))
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            clipboardHistory: clipboardHistory,
            extensions: try manager(in: root, script: """
                beacon.registerCommand("run", (query) => {
                  if (query === "fail") throw new Error("no luck");
                  return [{ title: query + "!", action: { type: "copy", text: query + "!" } }];
                });
                """)
        )
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }

        model.runExtensionCommand(extensionID: "test", commandID: "run")
        #expect(model.commandSession?.isLoading == false)
        #expect(model.results.isEmpty)

        model.query = "a"
        model.query = "ab"
        #expect(model.commandSession?.isLoading == true)
        try await waitUntil { model.commandSession?.isLoading == false }
        #expect(model.results.map(\.title) == ["ab!"])

        model.query = "abc"
        #expect(model.results.map(\.title) == ["ab!"])
        #expect(model.selectedResult == nil)
        model.runSelected()
        #expect(dismissalCount == 0)
        try await waitUntil { model.commandSession?.isLoading == false }
        #expect(model.selectedResult?.title == "abc!")

        model.query = "fail"
        try await waitUntil { model.commandSession?.isLoading == false }
        #expect(model.results.isEmpty)
        #expect(model.commandSession?.errorMessage?.contains("no luck") == true)

        model.query = " "
        #expect(model.commandSession?.isLoading == false)
        #expect(model.commandSession?.errorMessage == nil)
        model.goBack()
        #expect(model.commandSession == nil)
    }

    @Test @MainActor func liveCommandCanWaitForReturn() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = try manager(in: root, script: """
            beacon.registerCommand("run", (query) => [{ title: query + "!", action: { type: "copy", text: query } }]);
            """)
        let settings = try SettingsModel(defaults: isolatedDefaults(named: #function + ".settings"), extensions: manager)
        settings.openSettings(ofExtension: "test")
        #expect(settings.controls == [.liveCommandTrigger])
        #expect(settings.selectedControl == .liveCommandTrigger)
        #expect(settings.liveCommandTrigger == .pause)
        settings.activateSelectedControl()
        #expect(settings.liveCommandTrigger == .returnKey)
        let saved = ExtensionSettings(directory: root.appending(path: "ExtensionSettings"))
        #expect(saved.trigger(ofExtension: "test") == .returnKey)

        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            clipboardHistory: ClipboardHistory(defaults: isolatedDefaults(named: #function + ".clipboard")),
            extensions: manager
        )
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }
        model.runExtensionCommand(extensionID: "test", commandID: "run")
        model.runSelected()
        #expect(model.commandSession?.isLoading == false)

        model.query = "Hi"
        try await Task.sleep(for: .milliseconds(800))
        #expect(model.commandSession?.isWaitingForReturn == true)
        #expect(model.results.isEmpty)
        model.runSelected()
        #expect(model.commandSession?.isLoading == true)
        try await waitUntil { model.selectedResult?.title == "Hi!" }
        #expect(dismissalCount == 0)

        model.query = "Hi there"
        #expect(model.results.isEmpty)
        model.runSelected()
        try await waitUntil { model.selectedResult?.title == "Hi there!" }
        model.runSelected()
        #expect(dismissalCount == 1)
    }

    @Test @MainActor func launcherComesBackToTheTextUntilAResultIsUsed() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = try manager(in: root, script: """
            beacon.registerCommand("run", (query) => [{ title: query + "!", action: { type: "copy", text: query } }]);
            """)
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            clipboardHistory: ClipboardHistory(defaults: isolatedDefaults(named: #function + ".clipboard")),
            extensions: manager
        )
        model.runExtensionCommand(extensionID: "test", commandID: "run")
        model.query = "Hi"
        model.prepareForPresentation()
        #expect(model.query == "Hi")
        #expect(model.commandSession?.isLoading == true)
        try await waitUntil { model.selectedResult?.title == "Hi!" }
        model.prepareForPresentation()
        #expect(model.query == "Hi")
        #expect(model.selectedResult?.title == "Hi!")

        model.runSelected()
        model.prepareForPresentation()
        #expect(model.commandSession == nil)
        #expect(model.query.isEmpty)

        model.runExtensionCommand(extensionID: "test", commandID: "run")
        model.query = "Hi"
        manager.uninstall("test")
        model.prepareForPresentation()
        #expect(model.commandSession == nil)
    }

    @Test @MainActor func pastingCopiesTheTextAndReturnsToTheFieldOnceTheLauncherIsClosed() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("BeaconTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let workspace = WorkspaceSpy()
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            clipboardHistory: ClipboardHistory(
                pasteboard: pasteboard,
                storageURL: root.appending(path: "ClipboardHistory.json"),
                defaults: isolatedDefaults(named: #function + ".clipboard")
            ),
            extensions: try manager(in: root, script: """
                beacon.registerCommand("run", (query) => [{ title: query, action: { type: "paste", text: query } }]);
                """),
            workspace: workspace
        )
        var pasteCountWhenDismissed: Int?
        model.onDismiss = { pasteCountWhenDismissed = workspace.pasteCount }

        model.runExtensionCommand(extensionID: "test", commandID: "run")
        model.query = "Hi!"
        try await waitUntil { model.selectedResult != nil }
        #expect(model.chooseOption(.copy("Hi!")))
        #expect(workspace.pasteCount == 0)

        model.runSelected()
        #expect(pasteboard.string(forType: .string) == "Hi!")
        #expect(pasteCountWhenDismissed == 0)
        #expect(workspace.pasteCount == 1)
    }

    @Test func scriptsPasteOnlyTheTextTheyShow() throws {
        func run(_ item: String) throws -> [ExtensionItem] {
            try ExtensionRuntime.runCommand(
                "run",
                source: "beacon.registerCommand('run', () => [\(item)]);",
                access: ExtensionAccess(permissions: ExtensionPermissions())
            )
        }
        #expect(try run("{ title: 'a', action: { type: 'paste', text: 'a' } }").map(\.action) == [.paste("a")])
        #expect(throws: ExtensionError.self) { try run("{ title: 'a', action: { type: 'paste', text: 'b' } }") }
        #expect(throws: ExtensionError.self) {
            try run("""
                { title: 'a', action: { type: 'copy', text: 'a' }, \
                options: [{ title: 'a', action: { type: 'paste', text: 'b' } }] }
                """)
        }
    }

    @Test @MainActor func textIsNotPastedIntoButtonsAndLists() {
        for role in [nil, "AXTextField", "AXTextArea", "AXWebArea"] {
            #expect(FocusedField.mightAcceptText(role: role))
        }
        for role in ["AXButton", "AXOutline", "AXTable"] {
            #expect(!FocusedField.mightAcceptText(role: role))
        }
    }

    // MARK: - Helpers

    private static let setting = ExtensionManifest.Setting(id: "webhook", title: "Webhook", type: .url)
    private static let secret = ExtensionManifest.Setting(
        id: "token", title: "Token", type: .secret, header: "X-Token"
    )

    private func run(
        query: String,
        permissions: ExtensionPermissions,
        sender: ExtensionSender?,
        limits: ExtensionRuntime.Limits = ExtensionRuntime.Limits()
    ) throws -> [ExtensionItem] {
        try ExtensionRuntime.runCommand(
            "run",
            source: """
                beacon.registerCommand("run", (query) => {
                  const { status, headers, text } = beacon.post("webhook", { query });
                  const title = `${status} ${headers["x-kind"]} ${text}`;
                  return [{ title, action: { type: "copy", text } }];
                });
                """,
            query: query,
            access: ExtensionAccess(permissions: permissions),
            sender: sender,
            limits: limits
        )
    }

    private func manifest(
        settings: [ExtensionManifest.Setting] = [],
        permissions: ExtensionPermissions? = nil,
        commands: [ExtensionManifest.Command] = [.init(id: "run", title: "Run Live", live: true)]
    ) -> ExtensionManifest {
        ExtensionManifest(
            id: "test",
            name: "Test Extension",
            description: "An extension used by the tests.",
            version: "1.0.0",
            main: "main.js",
            commands: commands,
            settings: settings,
            permissions: permissions ?? ExtensionPermissions(send: !settings.isEmpty)
        )
    }

    @MainActor
    private func manager(
        in root: URL,
        settings: [ExtensionManifest.Setting] = [],
        isLive: Bool = true,
        script: String = ""
    ) throws -> ExtensionManager {
        let directory = root.appending(path: "installed", directoryHint: .isDirectory)
        let folder = directory.appending(path: "test", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let command = ExtensionManifest.Command(id: "run", title: "Run Live", live: isLive)
        try JSONEncoder().encode(manifest(settings: settings, commands: [command])).write(to: folder.appending(path: "manifest.json"))
        try Data(script.utf8).write(to: folder.appending(path: "main.js"))
        let manager = ExtensionManager(directory: directory, repositoryURL: root)
        manager.loadInstalledExtensions()
        return manager
    }
}

/// Answers requests without the network. The tests that use it run one after another.
private final class StubProtocol: URLProtocol, @unchecked Sendable {
    typealias Response = (status: Int, headers: [String: String], body: String)
    nonisolated(unsafe) private static var respond: ((URLRequest) -> Response)?

    static func session(respond: @escaping (URLRequest) -> Response) -> URLSession {
        self.respond = respond
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let response = Self.respond?(request), let url = request.url else { return }
        let httpResponse = HTTPURLResponse(
            url: url, statusCode: response.status, httpVersion: nil, headerFields: response.headers
        )!
        client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(response.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
