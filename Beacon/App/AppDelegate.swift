import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let updateCheckInterval: TimeInterval = 6 * 60 * 60

    private let dependencies = AppDependencies.forCurrentProcess()
    private let hotKeyManager = GlobalHotKeyManager()
    private lazy var launcherController = LauncherPanelController(
        model: dependencies.launcher,
        appearance: dependencies.appearance
    )
    private lazy var setupController = SetupWindowController(
        model: dependencies.setup,
        appearance: dependencies.appearance
    )
    private lazy var settingsController = makeSettingsController()
    private var timers: [Timer] = []
    private var isDuplicateInstance = false

    var shortcuts: ShortcutSettings { dependencies.shortcuts }

    func showLauncher() {
        if dependencies.setup.isNeeded {
            setupController.show()
        } else {
            launcherController.toggle()
        }
    }

    func showSettings() {
        showSettings(ofExtension: nil)
    }

    private func showSettings(ofExtension extensionID: String?) {
        if dependencies.setup.isNeeded {
            setupController.show()
        } else {
            settingsController.show(settingsOfExtension: extensionID)
        }
    }

    private func makeSettingsController() -> SettingsWindowController {
        let controller = SettingsWindowController { [dependencies] onClose in
            SettingsView(dependencies: dependencies, onClose: onClose)
        }
        controller.onHide = { [weak self] in self?.installUpdateIfIdle() }
        return controller
    }

    // MARK: - Lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !Self.isRunningUnitTests, Self.isAnotherInstanceRunning else { return }
        isDuplicateInstance = true
        NSApp.terminate(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !isDuplicateInstance else { return }
        NSApp.setActivationPolicy(.accessory)
        NSWindow.allowsAutomaticWindowTabbing = false

        connectLauncher()
        connectShortcut()
        connectSetup()
        startServices()

        let isOpenedInBackground = LoginItem.didOpenBeacon
            || CommandLine.arguments.contains(Updater.backgroundRelaunchArgument)
        if !Self.isRunningUnitTests, !isOpenedInBackground {
            showLauncher()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        dependencies.terminal.hangUp()
    }

    func applicationDidResignActive(_ notification: Notification) {
        installUpdateIfIdle()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        let shortcuts = dependencies.shortcuts
        guard shortcuts.shortcut.doubleTapModifier != nil, shortcuts.registrationError != nil else { return }
        register(shortcuts.shortcut)
    }

    // MARK: - Setup

    private func connectLauncher() {
        let launcher = dependencies.launcher
        launcher.onPresent = { [weak self] in self?.launcherController.show() }
        launcher.onDismiss = { [weak self] in self?.launcherController.hide() }
        launcher.onOpenSettings = { [weak self] in self?.showSettings() }
        launcher.onOpenExtensionSettings = { [weak self] in self?.showSettings(ofExtension: $0) }
        launcherController.onHide = { [weak self] in
            self?.dependencies.updater.markUpdateAsSeen()
            self?.installUpdateIfIdle()
        }
        dependencies.terminal.onProgramEnd = { [weak self] in self?.installUpdateIfIdle() }
        dependencies.updater.onUpdatePrepared = { [weak self] in self?.installUpdateIfIdle() }
    }

    private func connectShortcut() {
        hotKeyManager.onPressed = { [weak self] in self?.showLauncher() }
        dependencies.shortcuts.onChange = { [weak self] in self?.register($0) }
        register(dependencies.shortcuts.shortcut)
    }

    private func connectSetup() {
        dependencies.setup.onFinish = { [weak self] in
            guard let self else { return }
            setupController.close()
            startOptionalServices()
            showLauncher()
        }
    }

    private func startServices() {
        dependencies.applications.refresh()
        dependencies.extensions.loadInstalledExtensions()
        if !dependencies.setup.isNeeded {
            startOptionalServices()
        }
    }

    /// Waits for the setup, so that nothing is recorded or downloaded before the person has chosen.
    private func startOptionalServices() {
        // The unit test host shares the installed Beacon's history file, so it must not record into it.
        if !Self.isRunningUnitTests {
            Task { await dependencies.clipboardHistory.start() }
        }

#if !DEBUG
        let updater = dependencies.updater
        Task { await updater.checkForUpdates() }
        repeatEvery(Self.updateCheckInterval) { await updater.checkForUpdates() }
#endif
    }

    private func repeatEvery(_ interval: TimeInterval, _ action: @escaping @MainActor () async -> Void) {
        timers.append(Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            Task { @MainActor in await action() }
        })
    }

    private func register(_ shortcut: KeyboardShortcut) {
        dependencies.shortcuts.registrationError = hotKeyManager.register(shortcut: shortcut)
    }

    private func installUpdateIfIdle() {
        guard dependencies.updater.automaticallyInstallsUpdates,
              !NSApp.isActive,
              !dependencies.terminal.isRunningProgram,
              !NSApp.windows.contains(where: { $0 is FloatingPanel && $0.isVisible }) else { return }
        dependencies.updater.installAndRelaunch(inBackground: true)
    }

    // MARK: - Process

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private static var isAnotherInstanceRunning: Bool {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else { return false }
        let currentProcessIdentifier = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .contains { $0.processIdentifier != currentProcessIdentifier }
    }
}
