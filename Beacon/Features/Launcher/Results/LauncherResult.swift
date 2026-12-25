import AppKit

/// Compares every property because `@Observable` skips notifying views when `results` is set to an equal value.
struct LauncherResult: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let symbolName: String
    let tint: BeaconTint
    var icon: NSImage?
    var thumbnail: NSImage?
    let target: LauncherTarget

    var isExtensionCommand: Bool {
        if case .extensionCommand = target { return true }
        return false
    }

    /// Text to copy or paste is worth reading in full before it is used.
    var titleLineLimit: Int {
        if case .extensionItem(let item) = target, item.action.text != nil { return 100 }
        return 1
    }

    /// All applications have the same subtitle, and so do all saved commands. Searching it would find every one.
    var searchableSubtitle: String {
        switch target {
        case .application, .savedCommand: ""
        default: subtitle
        }
    }

    var canBeFavorite: Bool {
        ![LauncherResultID.webSearch, LauncherResultID.calculation, LauncherResultID.update].contains(id)
    }
}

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
    case savedCommand(String)
    case newSavedCommand
    case saveCommand(String)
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
    static let newSavedCommand = "command:new-command"
    static let saveCommand = "command:save-command"
    static let applications = "command:applications"
    static let calculation = "command:calculation"
    static let update = "command:update"
    static let webSearch = "command:web-search"
}
