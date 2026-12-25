import Foundation
import ServiceManagement

@MainActor
struct AppDependencies {
    let appearance: AppearanceSettings
    let shortcuts: ShortcutSettings
    let applications: ApplicationIndex
    let clipboardHistory: ClipboardHistory
    let terminal: TerminalSession
    let extensions: ExtensionManager
    let updater: Updater
    let loginItem: LoginItem
    let setup: SetupModel
    let launcher: LauncherModel

    private nonisolated static var clipboardKeychainService: String {
#if DEBUG
        "com.dhkey.Beacon.ClipboardHistory.Debug"
#else
        "com.dhkey.Beacon.ClipboardHistory"
#endif
    }

    init(
        defaults: UserDefaults = .standard,
        clipboardDirectory: URL = ClipboardStore.defaultDirectory,
        clipboardKeychain: ClipboardKeychain = SystemClipboardKeychain(service: clipboardKeychainService),
        extensionsDirectory: URL = ExtensionManager.defaultDirectory,
        loginService: LoginService = SMAppService.mainApp
    ) {
        let workspace = SystemWorkspace()
        appearance = AppearanceSettings(defaults: defaults)
        shortcuts = ShortcutSettings(defaults: defaults)
        applications = ApplicationIndex()
        let clipboardStore = ClipboardStore(directory: clipboardDirectory, keychain: clipboardKeychain)
        clipboardHistory = ClipboardHistory(store: clipboardStore, defaults: defaults)
        terminal = TerminalSession()
        extensions = ExtensionManager(directory: extensionsDirectory)
        updater = Updater(defaults: defaults)
        updater.onWillInstallUpdate = clipboardStore.share(withApplicationAt:)
        loginItem = LoginItem(service: loginService)
        setup = SetupModel(
            clipboardHistory: clipboardHistory,
            updater: updater,
            loginItem: loginItem,
            defaults: defaults
        )
        launcher = LauncherModel(
            favorites: FavoritesStore(defaults: defaults),
            applications: applications,
            calculations: CalculationSearch(exchangeRates: ExchangeRates()),
            clipboardHistory: clipboardHistory,
            terminal: terminal,
            savedCommands: SavedCommandsStore(defaults: defaults),
            extensions: extensions,
            updater: updater,
            workspace: workspace
        )
    }
}

extension AppDependencies {
    static var preview: AppDependencies {
        AppDependencies(defaults: UserDefaults(suiteName: "BeaconPreview")!)
    }

    static func forCurrentProcess() -> AppDependencies {
#if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["BEACON_UI_TESTING"] == "1" {
            return uiTesting(environment: environment)
        }
#endif
        return AppDependencies()
    }

#if DEBUG
    private static func uiTesting(environment: [String: String]) -> AppDependencies {
        let suiteName = "BeaconUITests"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(environment["BEACON_UI_TEST_FIRST_LAUNCH"] != "1", forKey: SetupModel.isFinishedKey)
        if let favoriteIDs = environment["BEACON_UI_TEST_FAVORITE_IDS"] {
            defaults.set(favoriteIDs.split(separator: "\n").map(String.init), forKey: FavoritesStore.key)
        }

        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appending(path: "BeaconUITests-\(UUID().uuidString)", directoryHint: .isDirectory)
        return AppDependencies(
            defaults: defaults,
            clipboardDirectory: temporaryDirectory,
            clipboardKeychain: InMemoryClipboardKeychain(),
            extensionsDirectory: environment["BEACON_UI_TEST_EXTENSIONS_DIRECTORY"]
                .map { URL(filePath: $0, directoryHint: .isDirectory) }
                ?? temporaryDirectory.appending(path: "Extensions", directoryHint: .isDirectory),
            loginService: InMemoryLoginService()
        )
    }

    private final class InMemoryLoginService: LoginService {
        private(set) var status = SMAppService.Status.notRegistered

        func register() {
            status = .enabled
        }

        func unregister() {
            status = .notRegistered
        }
    }
#endif
}

extension SettingsView {
    init(dependencies: AppDependencies, onClose: @escaping () -> Void) {
        self.init(
            model: SettingsModel(
                appearance: dependencies.appearance,
                shortcuts: dependencies.shortcuts,
                clipboardHistory: dependencies.clipboardHistory,
                extensions: dependencies.extensions,
                updater: dependencies.updater,
                loginItem: dependencies.loginItem,
                onManageExtensions: dependencies.launcher.presentExtensions,
                onInstallUpdate: dependencies.launcher.installUpdate
            ),
            onClose: onClose
        )
    }
}
