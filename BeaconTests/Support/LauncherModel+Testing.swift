import AppKit
@testable import Beacon

extension LauncherModel {
    /// Builds a launcher in which a test replaces only the services it is about.
    convenience init(
        defaults: UserDefaults,
        applications: ApplicationIndex? = nil,
        clipboardHistory: ClipboardHistory? = nil,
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
            extensions: extensions ?? ExtensionManager(),
            updater: updater ?? Updater(defaults: defaults),
            workspace: workspace
        )
    }
}

/// Records what would be opened instead of opening it.
@MainActor
final class WorkspaceSpy: Workspace {
    private(set) var openedURLs: [URL] = []
    private(set) var openedApplications: [URL] = []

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
