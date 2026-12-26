import Foundation

extension LauncherModel {
    var selectedExtensionListing: ExtensionManager.Listing? {
        guard case .extensionListing(let listing) = selectedResult?.target else { return nil }
        return listing
    }

    var listingIDShowingPermissions: String? {
        extensionControls.listingIDShowingPermissions
    }

    func togglePermissions(of listing: ExtensionManager.Listing) {
        extensionControls.togglePermissions(of: listing)
    }

    func installOrUpdate(_ listing: ExtensionManager.Listing) {
        if extensionControls.startInstallation(of: listing) {
            deselectExtensionButton()
        }
    }

    func applicationName(for bundleIdentifier: String) -> String? {
        workspace.name(ofApplication: bundleIdentifier)
    }

    func refreshExtensionCatalog() {
        Task {
            await extensions.refreshCatalog()
            reloadExtensionResults()
        }
    }

    @discardableResult
    func uninstallSelectedExtension() -> Bool {
        guard let listing = selectedExtensionListing else { return false }
        return extensionControls.uninstall(listing)
    }

    func runExtensionCommand(extensionID: String, commandID: String) {
        guard let installedExtension = extensions.installedExtension(withID: extensionID),
              let command = installedExtension.manifest.commands.first(where: { $0.id == commandID }) else { return }

        guard extensions.settings.isComplete(for: installedExtension) else {
            openExtensionSettings(extensionID)
            return
        }

        let icon = extensionResults.image(for: installedExtension.manifest.icon)
        let session = ExtensionCommandSession(command: command, installedExtension: installedExtension, icon: icon)
        show(.extensionCommand(session))

        if !session.isLive {
            commandRunner.run(session)
        }
    }

    private var commandText: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Runs a live command for the typed text once the person pauses, or lets it wait for Return.
    func refreshLiveCommand() {
        commandRunner.cancelLiveRun()
        guard var session = commandSession, session.isLive else { return }

        let text = commandText
        session.isWaitingForReturn = runsCommandOnReturn && !text.isEmpty
        session.isLoading = !session.isWaitingForReturn && !text.isEmpty
        session.errorMessage = nil
        if !session.isLoading {
            session.items = []
        }
        updateCommandSession(session)

        if session.isLoading {
            commandRunner.runLive(session, query: text, after: session.liveDelay)
        }
    }

    func runWaitingCommand() {
        guard var session = commandSession else { return }
        session.isWaitingForReturn = false
        session.isLoading = true
        updateCommandSession(session)
        commandRunner.runLive(session, query: commandText)
    }

    func finish(_ session: ExtensionCommandSession, with outcome: ExtensionCommandRunner.Outcome) {
        // The person may have gone back or run another command in the meantime.
        guard commandSession?.id == session.id else { return }

        var session = session
        switch outcome {
        case .success(let items):
            session.items = extensionResults.items(items, fromExtension: session.installedExtension.id)
        case .failure(let error):
            session.items = []
            session.errorMessage = error.localizedDescription
        }
        session.isLoading = false
        updateCommandSession(session)
        rebuildResults()
    }
}
