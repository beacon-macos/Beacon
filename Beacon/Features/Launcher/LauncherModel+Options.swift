extension LauncherModel {
    var hasOptionsForSelection: Bool {
        selectedResult.map { !options(for: $0).isEmpty } ?? false
    }

    func options(for result: LauncherResult) -> [ResultOption] {
        let favorite = !isShowingPage && result.canBeFavorite
            ? [ResultOption.toggleFavorite(isFavorite: isFavorite(result))]
            : []
        return switch result.target {
        case .application(let url):
            favorite + ApplicationResults.options(for: url)
        case .url(let url):
            favorite + ResultOption.options(for: url)
        case .extensionCommand(let extensionID, _):
            favorite
                + settingsOptions(forExtension: extensionID)
                + [ExtensionResults.uninstallOption(forExtension: extensionID)]
        case .extensionItem(let item):
            extensionResults.options(for: item)
        case .extensionListing(let listing):
            extensions.busyExtensionIDs.contains(listing.id) ? [] : ExtensionResults.options(
                for: listing,
                isUpdateAvailable: extensions.isUpdateAvailable(for: listing.id),
                isShowingPermissions: listingIDShowingPermissions == listing.id
            ) + settingsOptions(forExtension: listing.id)
        case .clipboardEntry(let entry):
            ClipboardResults.options(for: entry)
        case .terminal:
            terminalSession.map(TerminalResults.options) ?? favorite
        case .savedCommand(let command):
            favorite + SavedCommandResults.options(for: command)
        case .saveCommand:
            []
        case .settings, .extensions, .clipboardHistory, .newSavedCommand, .copy, .reloadExchangeRates, .checkForUpdates, .update:
            favorite
        }
    }

    private func settingsOptions(forExtension id: String) -> [ResultOption] {
        guard let installedExtension = extensions.installedExtension(withID: id),
              installedExtension.hasSettingsPage else { return [] }
        return [ExtensionResults.settingsOption(forExtension: id)]
    }
}
