import AppKit

/// One row of the launcher. Each feature creates its own results in its `…Results.swift` file.
///
/// Compares every property because `@Observable` skips notifying views when `results` is set to an equal value.
struct LauncherResult: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let symbolName: String
    let tint: BeaconTint
    var icon: NSImage?
    let target: LauncherTarget

    var isExtensionCommand: Bool {
        if case .extensionCommand = target { return true }
        return false
    }

    /// Every application has the same subtitle, so searching it would find all of them.
    var searchableSubtitle: String {
        if case .application = target { return "" }
        return subtitle
    }

    /// Results that exist only for the current query or release cannot be favorites.
    var canBeFavorite: Bool {
        ![LauncherResultID.webSearch, LauncherResultID.calculation, LauncherResultID.update].contains(id)
    }
}

/// What happens when a result is run.
enum LauncherTarget: Hashable {
    case application(URL)
    case settings
    case extensions
    case url(URL)
    case extensionCommand(extensionID: String, commandID: String)
    case extensionItem(ExtensionItem)
    case extensionListing(ExtensionManager.Listing)
    case clipboardHistory
    case clipboardEntry(ClipboardHistory.Entry)
    case terminal
    case copy(String)
    case reloadExchangeRates
    case checkForUpdates
    case update
}

/// Identifiers of Beacon's own results. Favorites are saved by identifier, so these must not change.
enum LauncherResultID {
    static let settings = "command:settings"
    static let extensions = "command:extensions"
    static let clipboardHistory = "command:clipboard-history"
    static let terminal = "command:terminal"
    static let applications = "command:applications"
    static let calculation = "command:calculation"
    static let update = "command:update"
    static let webSearch = "command:web-search"
}
