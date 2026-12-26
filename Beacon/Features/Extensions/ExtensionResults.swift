import AppKit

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
                target: .extensionItem(item)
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

    func options(for item: ExtensionItem) -> [ResultOption] {
        let customOptions = (item.options ?? []).prefix(ExtensionItem.maximumOptionCount).map { option in
            ResultOption(
                title: option.title,
                symbolName: option.icon?.symbol ?? "arrow.up.forward",
                icon: image(for: option.icon),
                action: .extensionAction(option.action)
            )
        }
        switch item.action {
        case .open(let target, _):
            guard let url = ExtensionAction.url(forTarget: target) else { return customOptions }
            return customOptions + ResultOption.options(for: url)
        case .paste(let text):
            return customOptions + [ResultOption(title: "Copy", symbolName: "doc.on.doc", action: .copy(text))]
        case .copy:
            return customOptions
        }
    }

    static func options(
        for listing: ExtensionManager.Listing,
        isUpdateAvailable: Bool,
        isShowingPermissions: Bool
    ) -> [ResultOption] {
        var options: [ResultOption] = []
        if !listing.isInstalled || isUpdateAvailable {
            options.append(ResultOption(
                title: listing.isInstalled ? "Update" : "Install",
                symbolName: "arrow.down.circle",
                action: .installExtension(listing)
            ))
        }
        options.append(ResultOption(
            title: isShowingPermissions ? "Hide Permissions" : "Show Permissions",
            symbolName: "lock.shield",
            action: .togglePermissions(listing)
        ))
        if listing.isInstalled {
            options.append(uninstallOption(forExtension: listing.id))
        }
        return options
    }

    static func settingsOption(forExtension id: String) -> ResultOption {
        ResultOption(title: "Extension Settings…", symbolName: "gearshape", action: .openExtensionSettings(id: id))
    }

    static func uninstallOption(forExtension id: String) -> ResultOption {
        ResultOption(
            title: "Uninstall Extension",
            symbolName: "trash",
            isDestructive: true,
            action: .uninstallExtension(id: id)
        )
    }

    func image(for icon: ExtensionIcon?) -> NSImage? {
        if let bundleIdentifier = icon?.app, let image = workspace.icon(forApplication: bundleIdentifier) {
            return image
        }
        guard let path = icon?.file.map({ ExtensionAccess.expandingTilde(in: $0) }),
              FileManager.default.fileExists(atPath: path) else { return nil }
        return workspace.icon(forFile: path)
    }
}
