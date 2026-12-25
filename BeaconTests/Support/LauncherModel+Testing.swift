import AppKit
@testable import Beacon

extension LauncherModel {
    convenience init(
        defaults: UserDefaults,
        applications: ApplicationIndex? = nil,
        clipboardHistory: ClipboardHistory? = nil,
        terminal: TerminalSession? = nil,
        exchangeRates: ExchangeRates? = nil,
        extensions: ExtensionManager? = nil,
        updater: Updater? = nil,
        workspace: Workspace = WorkspaceSpy(),
        locale: Locale = .autoupdatingCurrent
    ) {
        self.init(
            favorites: FavoritesStore(defaults: defaults),
            applications: applications ?? ApplicationIndex(discoverApplications: { [] }),
            calculations: CalculationSearch(exchangeRates: exchangeRates ?? ExchangeRates(), locale: locale),
            clipboardHistory: clipboardHistory ?? ClipboardHistory(defaults: defaults),
            terminal: terminal ?? .isolated(),
            savedCommands: SavedCommandsStore(defaults: defaults),
            extensions: extensions ?? ExtensionManager(),
            updater: updater ?? Updater(defaults: defaults),
            workspace: workspace
        )
    }
}

extension LauncherModel {
    func chooseOption(_ action: ResultOption.Action) -> Bool {
        toggleOptions()
        guard let index = optionsMenu?.options.firstIndex(where: { $0.action == action }) else {
            closeOptions()
            return false
        }
        moveSelection(by: index)
        runSelected()
        return true
    }
}

@MainActor
final class WorkspaceSpy: Workspace {
    private(set) var openedURLs: [URL] = []
    private(set) var openedApplications: [URL] = []
    private(set) var shownURLs: [URL] = []
    private(set) var trashedURLs: [URL] = []
    private(set) var pasteCount = 0
    var trashError: Error?

    nonisolated init() {}

    func open(_ url: URL) {
        openedURLs.append(url)
    }

    func open(_ url: URL, inApplication bundleIdentifier: String) {
        openedURLs.append(url)
    }

    func openApplication(at url: URL) {
        openedApplications.append(url)
    }

    func showInFinder(_ url: URL) {
        shownURLs.append(url)
    }

    func pasteIntoFocusedField() {
        pasteCount += 1
    }

    func moveToTrash(_ url: URL) async throws {
        if let trashError { throw trashError }
        trashedURLs.append(url)
    }

    func icon(forFile path: String) -> NSImage {
        NSImage()
    }

    func icon(forApplication bundleIdentifier: String) -> NSImage? {
        nil
    }

    func name(ofApplication bundleIdentifier: String) -> String? {
        nil
    }
}
