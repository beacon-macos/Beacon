import Foundation
import Observation

@MainActor
@Observable
final class LauncherModel {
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
    private(set) var optionsMenu: ResultOptionsMenu?
    private(set) var errorMessage: String?
    private var selection = ResultSelection()

    @ObservationIgnored var onPresent: (() -> Void)?
    @ObservationIgnored var onDismiss: (() -> Void)?
    @ObservationIgnored var onOpenSettings: (() -> Void)?
    @ObservationIgnored var onOpenExtensionSettings: ((_ extensionID: String) -> Void)?

    let applications: ApplicationIndex
    let extensions: ExtensionManager
    let clipboardHistory: ClipboardHistory
    let terminal: TerminalSession
    let updater: Updater
    let favorites: FavoritesStore
    let savedCommands: SavedCommandsStore
    let calculations: CalculationSearch
    let workspace: Workspace

    private let search: LauncherSearch
    let extensionResults: ExtensionResults
    let extensionControls: ExtensionListingControls
    let commandRunner: ExtensionCommandRunner
    private let clipboardResults: ClipboardResults
    private let imagePreviewer: ClipboardImagePreviewer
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
        extensionControls = ExtensionListingControls(extensions: extensions)
        commandRunner = ExtensionCommandRunner(settings: extensions.settings)
        clipboardResults = ClipboardResults(workspace: workspace)
        imagePreviewer = ClipboardImagePreviewer(clipboardHistory: clipboardHistory)
        search = LauncherSearch(
            favorites: favorites,
            applications: applications,
            calculations: calculations,
            clipboardHistory: clipboardHistory,
            savedCommands: savedCommands,
            extensions: extensions,
            updater: updater,
            extensionResults: extensionResults,
            clipboardResults: clipboardResults
        )
        observeFeatures()
        reloadExtensionResults()
    }

    private func observeFeatures() {
        applications.onChange = { [weak self] in self?.rebuildResults() }
        calculations.onChange = { [weak self] in self?.rebuildResults() }
        updater.onChange = { [weak self] in self?.rebuildResults() }
        extensions.onInstalledExtensionsChanged = { [weak self] in self?.reloadExtensionResults() }
        commandRunner.onFinish = { [weak self] session, outcome in self?.finish(session, with: outcome) }
        imagePreviewer.onUnreadableImage = { [weak self] in self?.showUnreadableImageError() }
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

    func openExtensionSettings(_ extensionID: String) {
        dismiss()
        onOpenExtensionSettings?(extensionID)
    }

    func goBack() {
        if optionsMenu != nil {
            closeOptions()
        } else if imagePreview != nil {
            closeImagePreview()
        } else if listingIDShowingPermissions != nil {
            extensionControls.hidePermissions()
        } else if isShowingPage {
            show(.home)
        } else {
            dismiss()
        }
    }

    func dismiss() {
        onDismiss?()
    }

    func show(_ page: LauncherPage) {
        self.page = page
        extensionControls.hidePermissions()
        closeOptions()
        closeImagePreview()
        errorMessage = nil
        query = ""
        selectFirstResult()
        rebuildResults()
    }

    func updateCommandSession(_ session: ExtensionCommandSession) {
        page = .extensionCommand(session)
    }

    func showError(_ message: String?) {
        errorMessage = message
    }
}

// MARK: - Results

extension LauncherModel {
    var isQueryBlank: Bool {
        SearchMatcher.normalized(query).isEmpty
    }

    func rebuildResults() {
        let previousListingID = selectedExtensionListing?.id
        results = search.results(on: page, for: query)
        selection = selection.clamped(toResultCount: results.count)
        followPreviewedImage()
        deselectOutdatedExtensionButton(previousListingID: previousListingID)
        closeOutdatedOptions()
    }

    /// Return must not press a button of an extension that took the place of the selected one.
    private func deselectOutdatedExtensionButton(previousListingID: String?) {
        guard let selectedExtensionButton else { return }
        let listing = selectedExtensionListing
        if listing?.id != previousListingID
            || !extensionControls.buttons(of: listing).contains(selectedExtensionButton) {
            deselectExtensionButton()
        }
    }

    /// The options describe the result as it was when they were opened.
    private func closeOutdatedOptions() {
        guard let result = optionsMenu?.result else { return }
        if results.first(where: { $0.id == result.id })?.target != result.target {
            closeOptions()
        }
    }

    func reloadExtensionResults() {
        search.reloadExtensions()
        if commandSession == nil {
            rebuildResults()
        }
    }
}

// MARK: - Selection

extension LauncherModel {
    var selectedIndex: Int {
        selection.index
    }

    var isSettingsButtonSelected: Bool {
        selection.isSettingsButtonSelected
    }

    var selectedExtensionButton: ExtensionButton? {
        selection.extensionButton
    }

    var selectedResult: LauncherResult? {
        guard !isSettingsButtonSelected, !isShowingOutdatedItems, results.indices.contains(selectedIndex) else {
            return nil
        }
        return results[selectedIndex]
    }

    /// Whether the items still belong to the text before the last keystroke. They stay visible so the list does not
    /// flicker, but cannot be chosen.
    private var isShowingOutdatedItems: Bool {
        commandSession.map { $0.isLive && $0.isLoading } ?? false
    }

    func moveSelection(by offset: Int, wraps: Bool = true) {
        guard offset != 0 else { return }
        guard optionsMenu == nil else {
            optionsMenu?.moveSelection(by: offset)
            return
        }
        closeImagePreview()
        selection = selection.moved(by: offset, wraps: wraps, resultCount: results.count)
    }

    func selectResult(at index: Int) {
        guard results.indices.contains(index) else { return }
        closeImagePreview()
        selection = ResultSelection(index: index)
    }

    private func selectFirstResult() {
        selection = ResultSelection()
    }

    @discardableResult
    func moveExtensionButtonSelection(by offset: Int) -> Bool {
        let buttons = extensionControls.buttons(of: selectedExtensionListing)
        // The row itself comes before its first button.
        let currentPosition = selectedExtensionButton.flatMap(buttons.firstIndex) ?? -1
        let nextPosition = currentPosition + offset
        guard !buttons.isEmpty, nextPosition >= -1 else { return false }
        selection.extensionButton = nextPosition == -1 ? nil : buttons[min(nextPosition, buttons.count - 1)]
        return true
    }

    func deselectExtensionButton() {
        selection.extensionButton = nil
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

    func toggleFavorite(_ result: LauncherResult) {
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
            selection = ResultSelection(index: reorderedIndex)
        }
    }
}

// MARK: - Options menu

extension LauncherModel {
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
}

// MARK: - Clipboard history

extension LauncherModel {
    var imagePreview: ClipboardImagePreview? {
        imagePreviewer.preview
    }

    func copy(_ entry: ClipboardHistory.Entry, pastes: Bool) {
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

    func openImagePreview(of entry: ClipboardHistory.Entry) {
        errorMessage = nil
        imagePreviewer.open(entry)
    }

    func closeImagePreview() {
        imagePreviewer.close()
    }

    /// Something else may be copied while the image is shown, which moves it to another row.
    private func followPreviewedImage() {
        guard let imagePreview else { return }
        if let index = results.firstIndex(where: { $0.target == .clipboardEntry(imagePreview.entry) }) {
            selection = ResultSelection(index: index)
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

    @discardableResult
    func removeSelectedClipboardEntry() -> Bool {
        guard case .clipboardEntry(let entry) = selectedResult?.target else { return false }
        clipboardHistory.remove(entry)
        return true
    }
}
