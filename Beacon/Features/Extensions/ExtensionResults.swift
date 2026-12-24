import AppKit

/// Turns extension commands, their items, and the extension catalog into launcher results.
struct ExtensionResults {
    static let defaultSymbolName = "puzzlepiece.extension.fill"

    let workspace: Workspace

    func commands(of installedExtension: InstalledExtension) -> [LauncherResult] {
        let manifest = installedExtension.manifest
        let icon = image(for: manifest.icon)
        return manifest.commands.map { command in
            LauncherResult(
                id: "extension:\(manifest.id):\(command.id)",
                title: command.title,
                subtitle: command.subtitle ?? manifest.name,
                symbolName: manifest.icon?.symbol ?? Self.defaultSymbolName,
                tint: .blue,
                icon: icon,
                target: .extensionCommand(extensionID: manifest.id, commandID: command.id)
            )
        }
    }

    func items(_ items: [ExtensionItem], fromExtension extensionID: String) -> [LauncherResult] {
        items.enumerated().map { index, item in
            LauncherResult(
                id: "extension-item:\(extensionID):\(index)",
                title: item.title,
                subtitle: item.subtitle ?? "",
                symbolName: item.icon?.symbol ?? "circle.fill",
                tint: .blue,
                icon: image(for: item.icon),
                target: .extensionAction(item.action)
            )
        }
    }

    func listing(_ listing: ExtensionManager.Listing) -> LauncherResult {
        LauncherResult(
            id: "extension-listing:\(listing.id)",
            title: listing.name,
            subtitle: listing.description,
            symbolName: listing.icon?.symbol ?? Self.defaultSymbolName,
            tint: .blue,
            icon: image(for: listing.icon),
            target: .extensionListing(listing)
        )
    }

    func image(for icon: ExtensionIcon?) -> NSImage? {
        if let bundleIdentifier = icon?.app, let image = workspace.icon(forApplication: bundleIdentifier) {
            return image
        }
        guard let path = icon?.file.map(ExtensionRuntime.expandingTilde),
              FileManager.default.fileExists(atPath: path) else { return nil }
        return workspace.icon(forFile: path)
    }
}
