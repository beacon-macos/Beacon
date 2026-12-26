import Foundation

extension LauncherModel {
    func runSelected() {
        if optionsMenu != nil {
            chooseSelectedOption()
        } else if isSettingsButtonSelected {
            openSettings()
        } else if let selectedExtensionButton, let listing = selectedExtensionListing {
            press(selectedExtensionButton, of: listing)
        } else if let imagePreview {
            copy(imagePreview.entry, pastes: true)
        } else if commandSession?.isWaitingForReturn == true {
            runWaitingCommand()
        } else if let selectedResult {
            run(selectedResult)
        }
    }

    private func run(_ result: LauncherResult) {
        switch result.target {
        case .application(let url):
            workspace.openApplication(at: url)
            dismiss()
        case .url(let url):
            workspace.open(url)
            dismiss()
        case .extensionItem(let item):
            perform(item.action)
        case .clipboardEntry(let entry):
            if entry.image == nil {
                copy(entry, pastes: true)
            } else {
                openImagePreview(of: entry)
            }
        case .copy(let text):
            clipboardHistory.copy(text)
            dismiss()
        case .settings:
            openSettings()
        case .extensions:
            openExtensions()
        case .clipboardHistory:
            openClipboardHistory()
        case .terminal:
            openTerminal()
        case .savedCommand(let command):
            runSavedCommand(command)
        case .newSavedCommand:
            openNewSavedCommand()
        case .saveCommand(let command):
            saveCommand(command)
        case .extensionCommand(let extensionID, let commandID):
            runExtensionCommand(extensionID: extensionID, commandID: commandID)
        case .extensionListing(let listing):
            installOrUpdate(listing)
        case .reloadExchangeRates:
            calculations.reloadExchangeRates()
        case .checkForUpdates:
            Task { await updater.checkForUpdates() }
        case .update:
            installUpdate()
        }
    }

    func perform(_ action: ResultOption.Action, on result: LauncherResult) {
        switch action {
        case .toggleFavorite:
            toggleFavorite(result)
        case .showInFinder(let url):
            workspace.showInFinder(url)
            dismiss()
        case .copy(let text):
            clipboardHistory.copy(text)
            dismiss()
        case .extensionAction(let action):
            perform(action)
        case .openExtensionSettings(let id):
            openExtensionSettings(id)
        case .openFolder(let url, let application):
            workspace.open(url, inApplication: application)
            dismiss()
        case .leaveTerminal:
            show(.home)
        case .stopTerminalProgram:
            terminalSession?.stopProgram()
        case .clearTerminal:
            terminalSession?.clear()
        case .newSavedCommand(let command):
            openNewSavedCommand(command)
        case .deleteSavedCommand(let command):
            deleteSavedCommand(command)
        case .moveToTrash(let url):
            moveToTrash(url, name: result.title)
        case .pasteClipboardEntry(let entry):
            copy(entry, pastes: true)
        case .copyClipboardEntry(let entry):
            copy(entry, pastes: false)
        case .removeClipboardEntry(let entry):
            clipboardHistory.remove(entry)
        case .installExtension(let listing):
            installOrUpdate(listing)
        case .togglePermissions(let listing):
            togglePermissions(of: listing)
        case .uninstallExtension(let id):
            extensions.uninstall(id)
            // The Extensions page shows the error itself.
            showError(isShowingExtensions ? nil : extensions.errorMessage)
        }
    }

    func installUpdate() {
        if updater.canInstallUpdate {
            Task { await updater.installUpdate() }
        } else if let pageURL = updater.release?.pageURL {
            workspace.open(pageURL)
            dismiss()
        }
    }

    func openChangelog() {
        workspace.open(updater.changelogURL)
        dismiss()
    }

    func deleteSelected() {
        closeOptions()
        if isShowingExtensions {
            uninstallSelectedExtension()
        } else if isShowingClipboardHistory {
            removeSelectedClipboardEntry()
        }
    }

    private func perform(_ action: ExtensionAction) {
        if var session = commandSession {
            session.isFinished = true
            updateCommandSession(session)
        }
        dismiss()
        switch action {
        case .open(let target, let application):
            guard let url = ExtensionAction.url(forTarget: target) else { return }
            if let application {
                workspace.open(url, inApplication: application)
            } else {
                workspace.open(url)
            }
        case .copy(let text):
            clipboardHistory.copy(text)
        case .paste(let text):
            clipboardHistory.copy(text)
            workspace.pasteIntoFocusedField()
        }
    }

    private func press(_ button: ExtensionButton, of listing: ExtensionManager.Listing) {
        switch button {
        case .permissions: togglePermissions(of: listing)
        case .install: installOrUpdate(listing)
        case .uninstall: uninstallSelectedExtension()
        }
    }

    private func moveToTrash(_ applicationURL: URL, name: String) {
        Task {
            do {
                try await workspace.moveToTrash(applicationURL)
                applications.remove(applicationURL)
            } catch CocoaError.userCancelled {
                // macOS asked for a password or a confirmation, and the person refused.
            } catch {
                showError("Couldn’t move “\(name)” to the Trash. \(error.localizedDescription)")
            }
        }
    }
}
