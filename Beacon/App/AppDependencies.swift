import Foundation

/// Creates Beacon's services and passes each one what it needs.
///
/// This is the only place that knows how the features are put together. Types receive their dependencies in
/// `init`, so tests can replace any of them.
@MainActor
struct AppDependencies {
    let appearance: AppearanceSettings
    let shortcuts: ShortcutSettings
    let applications: ApplicationIndex
    let clipboardHistory: ClipboardHistory
    let terminal: TerminalSession
    let extensions: ExtensionManager
    let updater: Updater
    let setup: SetupModel
    let launcher: LauncherModel

    init(
        defaults: UserDefaults = .standard,
        clipboardStorageURL: URL = ClipboardHistory.defaultStorageURL,
        extensionsDirectory: URL = ExtensionManager.defaultDirectory
    ) {
        let workspace = SystemWorkspace()
        appearance = AppearanceSettings(defaults: defaults)
        shortcuts = ShortcutSettings(defaults: defaults)
        applications = ApplicationIndex()
        clipboardHistory = ClipboardHistory(storageURL: clipboardStorageURL, defaults: defaults)
        terminal = TerminalSession()
        extensions = ExtensionManager(directory: extensionsDirectory)
        updater = Updater(defaults: defaults)
        setup = SetupModel(clipboardHistory: clipboardHistory, updater: updater, defaults: defaults)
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

    /// The real services, or isolated ones when the UI tests launch Beacon.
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
            clipboardStorageURL: temporaryDirectory.appending(path: "ClipboardHistory.json"),
            extensionsDirectory: environment["BEACON_UI_TEST_EXTENSIONS_DIRECTORY"]
                .map { URL(filePath: $0, directoryHint: .isDirectory) }
                ?? temporaryDirectory.appending(path: "Extensions", directoryHint: .isDirectory)
        )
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
                updater: dependencies.updater,
                onManageExtensions: dependencies.launcher.presentExtensions,
                onInstallUpdate: dependencies.launcher.installUpdate
            ),
            onClose: onClose
        )
    }
}
