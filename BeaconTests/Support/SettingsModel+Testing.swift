import AppKit
@testable import Beacon

extension SettingsModel {
    convenience init(
        defaults: UserDefaults,
        extensions: ExtensionManager? = nil,
        loginService: LoginService = LoginServiceStub(),
        onManageExtensions: @escaping () -> Void = {}
    ) throws {
        let directory = try temporaryDirectory()
        self.init(
            appearance: AppearanceSettings(defaults: defaults),
            shortcuts: ShortcutSettings(defaults: defaults),
            clipboardHistory: ClipboardHistory(
                pasteboard: NSPasteboard(name: NSPasteboard.Name("BeaconTests.\(UUID().uuidString)")),
                storageURL: directory.appending(path: "ClipboardHistory.json"),
                defaults: defaults
            ),
            extensions: extensions ?? ExtensionManager(directory: directory.appending(path: "Extensions")),
            updater: Updater(defaults: defaults),
            loginItem: LoginItem(service: loginService),
            onManageExtensions: onManageExtensions,
            onInstallUpdate: {}
        )
    }
}
