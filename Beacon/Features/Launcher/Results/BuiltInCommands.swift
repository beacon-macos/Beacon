import Foundation

extension LauncherResult {
    /// Commands that are always available, whatever is installed.
    static let builtInCommands = [
        LauncherResult(
            id: LauncherResultID.settings,
            title: "Beacon Settings",
            subtitle: "Shortcut and launcher preferences",
            symbolName: "gearshape.fill",
            tint: .clay,
            target: .settings
        ),
        LauncherResult(
            id: LauncherResultID.extensions,
            title: "Manage Extensions",
            subtitle: "Install, update, and remove Beacon extensions",
            symbolName: ExtensionResults.defaultSymbolName,
            tint: .blue,
            target: .extensions
        ),
        LauncherResult(
            id: LauncherResultID.clipboardHistory,
            title: "Clipboard History",
            subtitle: "Find and copy text you copied before",
            symbolName: "doc.on.clipboard.fill",
            tint: .sand,
            target: .clipboardHistory
        ),
        .terminal,
        .newSavedCommand,
        LauncherResult(
            id: LauncherResultID.applications,
            title: "Applications",
            subtitle: "Open folder in Finder",
            symbolName: "square.grid.2x2.fill",
            tint: .sand,
            target: .url(URL(filePath: "/Applications"))
        )
    ]

    static func webSearch(for query: String) -> LauncherResult? {
        var components = URLComponents(string: "https://www.google.com/search")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components?.url else { return nil }
        return LauncherResult(
            id: LauncherResultID.webSearch,
            title: "Search the web for “\(query)”",
            subtitle: "Open in the default browser",
            symbolName: "globe",
            tint: .green,
            target: .url(url)
        )
    }
}
