import AppKit

/// What the launcher shows below the search field.
enum LauncherPage {
    /// Favorites, or matches for the query.
    case home
    case extensionCommand(ExtensionCommandSession)
    case extensions
    case clipboardHistory
    case terminal(TerminalSession)
}

extension LauncherPage {
    /// The chip that names an open page and leads back to all results.
    struct Chip {
        let title: String
        var icon: NSImage?
        let symbolName: String
        let accessibilityLabel: String
        let accessibilityIdentifier: String
    }

    var chip: Chip? {
        switch self {
        case .home:
            nil
        case .extensionCommand(let session):
            Chip(
                title: session.title,
                icon: session.icon,
                symbolName: session.symbolName,
                accessibilityLabel: "\(session.title), \(session.extensionName). Back to all results",
                accessibilityIdentifier: "extensionCommandChip"
            )
        case .extensions:
            Chip(
                title: "Extensions",
                symbolName: ExtensionResults.defaultSymbolName,
                accessibilityLabel: "Extensions. Back to all results",
                accessibilityIdentifier: "extensionsPageChip"
            )
        case .clipboardHistory:
            Chip(
                title: "Clipboard History",
                symbolName: "doc.on.clipboard.fill",
                accessibilityLabel: "Clipboard History. Back to all results",
                accessibilityIdentifier: "clipboardHistoryChip"
            )
        case .terminal(let session):
            Chip(
                title: session.directoryName,
                symbolName: "terminal.fill",
                accessibilityLabel: "Terminal in \(session.directoryPath). Back to all results",
                accessibilityIdentifier: "terminalChip"
            )
        }
    }

    var searchPlaceholder: String {
        switch self {
        case .home: "Search apps and commands"
        case .extensionCommand(let session): session.placeholder
        case .extensions: "Search extensions"
        case .clipboardHistory: "Search clipboard history"
        case .terminal(let session): session.isRunning ? "Send input to the running command" : "Run a command"
        }
    }
}
