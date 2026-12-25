import Foundation
import Observation

@MainActor
@Observable
final class LauncherModel {
    private static let maximumMatchCount = 30

    var query = "" {
        didSet {
            // The search field writes its text back on Return; keep the selection when nothing changed.
            guard query != oldValue else { return }
            closeOptions()
            closeImagePreview()
            errorMessage = nil
            selectFirstResult()
            refreshLiveCommand()
            rebuildResults()
        }
    }
    private(set) var page = LauncherPage.home
    private(set) var results: [LauncherResult] = []
    private(set) var selectedIndex = 0
    private(set) var isSettingsButtonSelected = false
    private(set) var selectedExtensionButton: ExtensionButton?
    private(set) var listingIDShowingPermissions: String?
    private(set) var optionsMenu: ResultOptionsMenu?
    private(set) var imagePreview: ClipboardImagePreview?
    private(set) var errorMessage: String?

    @ObservationIgnored var onPresent: (() -> Void)?
    @ObservationIgnored var onDismiss: (() -> Void)?
    @ObservationIgnored var onOpenSettings: (() -> Void)?
    @ObservationIgnored var onOpenExtensionSettings: ((_ extensionID: String) -> Void)?

    let applications: ApplicationIndex
    let extensions: ExtensionManager
    let clipboardHistory: ClipboardHistory
    private let terminal: TerminalSession
    let updater: Updater
    private let favorites: FavoritesStore
    private let savedCommands: SavedCommandsStore
    private let calculations: CalculationSearch
    private let workspace: Workspace

    private let extensionResults: ExtensionResults
    private let clipboardResults: ClipboardResults
    /// Kept between keystrokes because looking up extension icons is slow.
    private var extensionCommands: [LauncherResult] = []
    private var extensionListings: [LauncherResult] = []
    @ObservationIgnored private var liveCommandTask: Task<Void, Never>?
    @ObservationIgnored private var imagePreviewTask: Task<Void, Never>?
    @ObservationIgnored private var imageCopyTask: Task<Void, Never>?

    init(
        favorites: FavoritesStore,
        applications: ApplicationIndex,
        calculations: CalculationSearch,
        clipboardHistory: ClipboardHistory,
        terminal: TerminalSession,
        savedCommands: SavedCommandsStore,
        extensions: ExtensionManager,
        updater: Updater,
        workspace: Workspace
    ) {
        self.favorites = favorites
        self.applications = applications
        self.calculations = calculations
        self.clipboardHistory = clipboardHistory
        self.terminal = terminal
        self.savedCommands = savedCommands
        self.extensions = extensions
        self.updater = updater
        self.workspace = workspace
        extensionResults = ExtensionResults(workspace: workspace)
        clipboardResults = ClipboardResults(workspace: workspace)
        observeFeatures()
        reloadExtensionResults()
    }

    private func observeFeatures() {
        applications.onChange = { [weak self] in self?.rebuildResults() }
        calculations.onChange = { [weak self] in self?.rebuildResults() }
        updater.onChange = { [weak self] in self?.rebuildResults() }
        extensions.onInstalledExtensionsChanged = { [weak self] in self?.reloadExtensionResults() }
        terminal.onEnd = { [weak self] message in self?.closeTerminal(showing: message) }
        clipboardHistory.onChange = { [weak self] in
            guard let self else { return }
            clipboardResults.removeThumbnails(notIn: clipboardHistory.entries)
            guard isShowingClipboardHistory else { return }
            rebuildResults()
        }
    }
}

// MARK: - Pages

extension LauncherModel {
    var isShowingPage: Bool {
        if case .home = page { return false }
        return true
    }

    var isShowingExtensions: Bool {
        if case .extensions = page { return true }
        return false
    }

    var isShowingClipboardHistory: Bool {
        if case .clipboardHistory = page { return true }
        return false
    }

    var terminalSession: TerminalSession? {
        if case .terminal(let session) = page { return session }
        return nil
    }

    var isShowingTerminal: Bool {
        terminalSession != nil
    }

    var commandSession: ExtensionCommandSession? {
        if case .extensionCommand(let session) = page { return session }
        return nil
    }

    /// Whether the search field holds the text that a command works with, rather than a short search.
    var isEditingLongText: Bool {
        commandSession?.isLive ?? false
    }

    /// Starts on the home page, but returns to the terminal as it was, because a program may still run in it, and to a
    /// live command, so that a text is not lost when the launcher loses the focus.
    func prepareForPresentation() {
        if isShowingTerminal || hasUnfinishedText {
            closeOptions()
            errorMessage = nil
        } else {
            show(.home)
        }
        applications.refresh()
    }

    private var hasUnfinishedText: Bool {
        guard let session = commandSession, session.isLive, !session.isFinished else { return false }
        // The extension may have been updated or uninstalled in the meantime.
        return extensions.installedExtension(withID: session.installedExtension.id) == session.installedExtension
    }

    func openClipboardHistory() {
        show(.clipboardHistory)
    }

    func openExtensions() {
        show(.extensions)
        refreshExtensionCatalog()
    }

    func presentExtensions() {
        onPresent?()
        openExtensions()
    }

    func openSettings() {
        dismiss()
        onOpenSettings?()
    }

    private func openExtensionSettings(_ extensionID: String) {
        dismiss()
        onOpenExtensionSettings?(extensionID)
    }

    func goBack() {
        if optionsMenu != nil {
            closeOptions()
        } else if imagePreview != nil {
            closeImagePreview()
        } else if listingIDShowingPermissions != nil {
            listingIDShowingPermissions = nil
        } else if isShowingPage {
            show(.home)
        } else {
            dismiss()
        }
    }

    func dismiss() {
        onDismiss?()
    }

    private func show(_ page: LauncherPage) {
        self.page = page
        listingIDShowingPermissions = nil
        closeOptions()
        closeImagePreview()
        errorMessage = nil
        query = ""
        selectFirstResult()
        rebuildResults()
    }
}

// MARK: - Results

extension LauncherModel {
    private var normalizedQuery: String {
        SearchMatcher.normalized(query)
    }

    var isQueryBlank: Bool {
        normalizedQuery.isEmpty
    }

    private func rebuildResults() {
        let previousListingID = selectedExtensionListing?.id
        results = switch page {
        case .home: isQueryBlank ? favoriteResults() : matchingResults()
        case .extensionCommand(let session):
            session.isLive ? session.items : SearchMatcher.filtered(session.items, by: normalizedQuery)
        case .extensions: SearchMatcher.filtered(extensionListings, by: normalizedQuery)
        case .clipboardHistory: clipboardHistory.entries(matching: query).map(clipboardResults.result)
        case .terminal: [.terminal]
        case .newSavedCommand: SavedCommandResults.saving(query)
        }
        selectedIndex = min(selectedIndex, max(results.count - 1, 0))
        followPreviewedImage()

        // Return must not press a button of an extension that took the place of the selected one.
        let listing = selectedExtensionListing
        if let selectedExtensionButton,
           listing?.id != previousListingID || !extensionButtons(of: listing).contains(selectedExtensionButton) {
            self.selectedExtensionButton = nil
        }

        // The options describe the result as it was when they were opened.
        if let result = optionsMenu?.result, results.first(where: { $0.id == result.id })?.target != result.target {
            closeOptions()
        }
    }

    private func favoriteResults() -> [LauncherResult] {
        let resultsByID = Dictionary(uniqueKeysWithValues: searchableResults().map { ($0.id, $0) })
        let availableUpdate = updater.release == nil ? [] : [LauncherResult.update(from: updater)]
        return favorites.ids.compactMap { resultsByID[$0] } + availableUpdate
    }

    private func matchingResults() -> [LauncherResult] {
        let matches = SearchMatcher.bestMatches(in: searchableResults(), for: normalizedQuery)
        return [calculations.result(for: query)].compactMap(\.self)
            + matches.prefix(Self.maximumMatchCount)
            + [LauncherResult.webSearch(for: query)].compactMap(\.self)
    }

    private func searchableResults() -> [LauncherResult] {
        LauncherResult.builtInCommands
            + [.update(from: updater)]
            + savedCommands.commands.map(LauncherResult.savedCommand)
            + extensionCommands
            + applications.applications.map(LauncherResult.application)
    }

    private func reloadExtensionResults() {
        extensionCommands = extensions.installed.flatMap(extensionResults.commands)
        extensionListings = extensions.listings.map(extensionResults.listing)
        if commandSession == nil {
            rebuildResults()
        }
    }
}

// MARK: - Selection

extension LauncherModel {
    var selectedResult: LauncherResult? {
        guard !isSettingsButtonSelected, !isShowingOutdatedItems, results.indices.contains(selectedIndex) else {
            return nil
        }
        return results[selectedIndex]
    }

    func moveSelection(by offset: Int, wraps: Bool = true) {
        guard offset != 0 else { return }
        guard optionsMenu == nil else {
            optionsMenu?.moveSelection(by: offset)
            return
        }
        closeImagePreview()
        selectedExtensionButton = nil
        guard !results.isEmpty else {
            if offset > 0 || wraps {
                isSettingsButtonSelected = true
            }
            return
        }

        let currentPosition = isSettingsButtonSelected ? results.count : selectedIndex
        let goesAround = wraps && currentPosition == 0 && offset < 0
        let nextPosition = goesAround ? results.count : min(max(currentPosition + offset, 0), results.count)
        isSettingsButtonSelected = nextPosition == results.count
        selectedIndex = min(nextPosition, results.count - 1)
    }

    func selectResult(at index: Int) {
        guard results.indices.contains(index) else { return }
        closeImagePreview()
        selectedIndex = index
        isSettingsButtonSelected = false
        selectedExtensionButton = nil
    }

    private func selectFirstResult() {
        selectedIndex = 0
        isSettingsButtonSelected = false
        selectedExtensionButton = nil
    }
}

// MARK: - Favorites

extension LauncherModel {
    var favoriteIDs: [String] {
        favorites.ids
    }

    var canReorderFavoriteForSelection: Bool {
        isQueryBlank && !isShowingPage && selectedResult != nil
    }

    func isFavorite(_ result: LauncherResult) -> Bool {
        favorites.contains(result.id)
    }

    private func toggleFavorite(_ result: LauncherResult) {
        favorites.toggle(result.id)
        if isQueryBlank {
            rebuildResults()
        }
    }

    func moveFavoriteForSelection(by offset: Int) {
        let destinationIndex = selectedIndex + offset
        guard canReorderFavoriteForSelection, offset != 0,
              let selectedResult, results.indices.contains(destinationIndex),
              favorites.swap(selectedResult.id, with: results[destinationIndex].id) else { return }
        rebuildResults()

        if let reorderedIndex = results.firstIndex(where: { $0.id == selectedResult.id }) {
            selectedIndex = reorderedIndex
        }
    }
}

// MARK: - Options

extension LauncherModel {
    var hasOptionsForSelection: Bool {
        selectedResult.map { !options(for: $0).isEmpty } ?? false
    }

    func toggleOptions() {
        if optionsMenu != nil {
            closeOptions()
        } else if let selectedResult {
            errorMessage = nil
            optionsMenu = ResultOptionsMenu(result: selectedResult, options: options(for: selectedResult))
        }
    }

    func closeOptions() {
        optionsMenu = nil
    }

    func selectOption(at index: Int) {
        optionsMenu?.select(index)
    }

    func chooseSelectedOption() {
        guard let result = optionsMenu?.result, let action = optionsMenu?.chooseSelectedOption() else { return }
        closeOptions()
        perform(action, on: result)
    }

    private func options(for result: LauncherResult) -> [ResultOption] {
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

    private func perform(_ action: ResultOption.Action, on result: LauncherResult) {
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
            errorMessage = isShowingExtensions ? nil : extensions.errorMessage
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
                errorMessage = "Couldn’t move “\(name)” to the Trash. \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Running results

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

    func installUpdate() {
        if updater.canInstallUpdate {
            Task { await updater.installUpdate() }
        } else if let pageURL = updater.release?.pageURL {
            workspace.open(pageURL)
            dismiss()
        }
    }

    var isShowingUpdateNotice: Bool {
        updater.hasUnseenUpdate && !isShowingPage
    }

    func openChangelog() {
        workspace.open(updater.changelogURL)
        dismiss()
    }

    private func perform(_ action: ExtensionAction) {
        if var session = commandSession {
            session.isFinished = true
            page = .extensionCommand(session)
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

    private func copy(_ entry: ClipboardHistory.Entry, pastes: Bool) {
        switch entry.content {
        case .text(let text):
            clipboardHistory.copy(text, source: entry.source)
            finishCopying(pastes: pastes)
        case .image:
            copyImage(of: entry, pastes: pastes)
        }
    }

    private func copyImage(of entry: ClipboardHistory.Entry, pastes: Bool) {
        guard imageCopyTask == nil else { return }
        imageCopyTask = Task {
            defer { imageCopyTask = nil }
            if await clipboardHistory.copyImage(of: entry) {
                finishCopying(pastes: pastes)
            } else {
                showUnreadableImageError()
            }
        }
    }

    private func openImagePreview(of entry: ClipboardHistory.Entry) {
        errorMessage = nil
        imagePreview = ClipboardImagePreview(entry: entry)
        imagePreviewTask = Task {
            let image = await clipboardHistory.preview(of: entry, fitting: ClipboardImagePreview.size)
            guard !Task.isCancelled else { return }
            if let image {
                imagePreview?.image = image
            } else {
                showUnreadableImageError()
            }
        }
    }

    func closeImagePreview() {
        imagePreviewTask?.cancel()
        imagePreviewTask = nil
        guard imagePreview != nil else { return }
        imagePreview = nil
    }

    /// Something else may be copied while the image is shown, which moves it to another row.
    private func followPreviewedImage() {
        guard let imagePreview else { return }
        if let index = results.firstIndex(where: { $0.target == .clipboardEntry(imagePreview.entry) }) {
            selectedIndex = index
        } else {
            closeImagePreview()
        }
    }

    private func showUnreadableImageError() {
        closeImagePreview()
        errorMessage = "Couldn’t read this image. Copy it again to keep it in the history."
    }

    private func finishCopying(pastes: Bool) {
        dismiss()
        if pastes {
            workspace.pasteIntoFocusedField()
        }
    }

    func deleteSelected() {
        closeOptions()
        if isShowingExtensions {
            uninstallSelectedExtension()
        } else if isShowingClipboardHistory {
            removeSelectedClipboardEntry()
        }
    }

    @discardableResult
    func removeSelectedClipboardEntry() -> Bool {
        guard case .clipboardEntry(let entry) = selectedResult?.target else { return false }
        clipboardHistory.remove(entry)
        return true
    }
}

// MARK: - Terminal

extension LauncherModel {
    func openTerminal(with command: String = "") {
        show(.terminal(terminal))
        terminal.start()
        terminal.type(command)
    }

    /// The view calls this once the search field shows the query. A query that changes while the field still reports
    /// it would leave the `>` in the field.
    func openTerminalIfRequested() {
        guard case .home = page, query.first == ">" else { return }
        openTerminal(with: String(query.dropFirst().drop(while: \.isWhitespace)))
    }

    private func closeTerminal(showing message: String?) {
        guard isShowingTerminal else { return }
        show(.home)
        errorMessage = message
    }
}

// MARK: - Saved commands

extension LauncherModel {
    private func openNewSavedCommand(_ command: String = "") {
        show(.newSavedCommand)
        query = command
    }

    private func saveCommand(_ command: String) {
        savedCommands.add(command)
        let id = LauncherResult.savedCommand(command).id
        favorites.add(id)
        show(.home)
        selectedIndex = results.firstIndex { $0.id == id } ?? 0
    }

    private func deleteSavedCommand(_ command: String) {
        savedCommands.remove(command)
        favorites.remove(LauncherResult.savedCommand(command).id)
        rebuildResults()
    }

    /// The terminal can run only one program, which would take the command for its own input.
    private func runSavedCommand(_ command: String) {
        guard !terminal.isRunningProgram else {
            errorMessage = "“\(terminal.programName ?? "A program")” still runs in Quick Terminal. "
                + "End it to run “\(command)”."
            return
        }
        show(.terminal(terminal))
        terminal.run(command)
    }
}

// MARK: - Extensions

extension LauncherModel {
    var selectedExtensionListing: ExtensionManager.Listing? {
        guard case .extensionListing(let listing) = selectedResult?.target else { return nil }
        return listing
    }

    func togglePermissions(of listing: ExtensionManager.Listing) {
        listingIDShowingPermissions = listingIDShowingPermissions == listing.id ? nil : listing.id
    }

    @discardableResult
    func moveExtensionButtonSelection(by offset: Int) -> Bool {
        let buttons = extensionButtons(of: selectedExtensionListing)
        // The row itself comes before its first button.
        let currentPosition = selectedExtensionButton.flatMap(buttons.firstIndex) ?? -1
        let nextPosition = currentPosition + offset
        guard !buttons.isEmpty, nextPosition >= -1 else { return false }
        selectedExtensionButton = nextPosition == -1 ? nil : buttons[min(nextPosition, buttons.count - 1)]
        return true
    }

    private func extensionButtons(of listing: ExtensionManager.Listing?) -> [ExtensionButton] {
        guard let listing, !extensions.busyExtensionIDs.contains(listing.id) else { return [] }
        guard listing.isInstalled else { return [.permissions, .install] }
        guard extensions.isUpdateAvailable(for: listing.id) else { return [.permissions, .uninstall] }
        let isConfirming = listing.needsApproval && listingIDShowingPermissions == listing.id
        return isConfirming ? [.permissions, .uninstall, .install] : [.permissions, .install, .uninstall]
    }

    private func press(_ button: ExtensionButton, of listing: ExtensionManager.Listing) {
        switch button {
        case .permissions: togglePermissions(of: listing)
        case .install: installOrUpdate(listing)
        case .uninstall: uninstallSelectedExtension()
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
        guard let listing = selectedExtensionListing,
              listing.isInstalled,
              !extensions.busyExtensionIDs.contains(listing.id) else { return false }
        extensions.uninstall(listing.id)
        return true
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

        guard !session.isLive else { return }
        Task { await run(session) }
    }

    /// Whether the items still belong to the text before the last keystroke. They stay visible so the list does not
    /// flicker, but cannot be chosen.
    private var isShowingOutdatedItems: Bool {
        commandSession.map { $0.isLive && $0.isLoading } ?? false
    }

    /// Whether the open live command runs for the typed text only when the person presses Return.
    var runsCommandOnReturn: Bool {
        guard let session = commandSession, session.isLive else { return false }
        return extensions.settings.trigger(ofExtension: session.installedExtension.id) == .returnKey
    }

    /// Runs a live command for the typed text once the person pauses, or lets it wait for Return.
    private func refreshLiveCommand() {
        liveCommandTask?.cancel()
        guard var session = commandSession, session.isLive else { return }

        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        session.isWaitingForReturn = runsCommandOnReturn && !text.isEmpty
        session.isLoading = !session.isWaitingForReturn && !text.isEmpty
        session.errorMessage = nil
        if !session.isLoading {
            session.items = []
        }
        page = .extensionCommand(session)

        guard session.isLoading else { return }
        liveCommandTask = Task {
            try? await Task.sleep(for: session.liveDelay)
            guard !Task.isCancelled else { return }
            await run(session, query: text)
        }
    }

    private func runWaitingCommand() {
        guard var session = commandSession else { return }
        session.isWaitingForReturn = false
        session.isLoading = true
        page = .extensionCommand(session)
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        liveCommandTask = Task { await run(session, query: text) }
    }

    private func run(_ session: ExtensionCommandSession, query: String? = nil) async {
        let outcome = await ExtensionRuntime.run(
            session.commandID,
            in: session.installedExtension,
            query: query,
            sender: .posting(
                with: session.installedExtension.settings,
                values: extensions.settings.values(for: session.installedExtension)
            )
        )
        // The person may have typed more, gone back, or run another command in the meantime.
        guard !Task.isCancelled, commandSession?.id == session.id else { return }

        var session = session
        switch outcome {
        case .success(let items):
            session.items = extensionResults.items(items, fromExtension: session.installedExtension.id)
        case .failure(let error):
            session.items = []
            session.errorMessage = error.localizedDescription
        }
        session.isLoading = false
        page = .extensionCommand(session)
        rebuildResults()
    }

    func installOrUpdate(_ listing: ExtensionManager.Listing) {
        guard !listing.isInstalled || extensions.isUpdateAvailable(for: listing.id) else { return }
        if listing.needsApproval, listingIDShowingPermissions != listing.id {
            listingIDShowingPermissions = listing.id
            return
        }
        listingIDShowingPermissions = nil
        selectedExtensionButton = nil
        Task { await extensions.install(listing.id) }
    }
}
