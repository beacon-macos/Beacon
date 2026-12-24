import Foundation
import Observation

/// Holds the launcher's state: the query, the open page, its results, and the selection.
///
/// Features do the actual work and describe it as `LauncherResult`s. The model decides which results to show
/// and passes the selected one back to its feature.
@MainActor
@Observable
final class LauncherModel {
    private static let maximumMatchCount = 30

    var query = "" {
        didSet {
            // The search field writes its text back on Return; keep the selection when nothing changed.
            guard query != oldValue else { return }
            selectFirstResult()
            rebuildResults()
        }
    }
    private(set) var page = LauncherPage.home
    private(set) var results: [LauncherResult] = []
    private(set) var selectedIndex = 0
    private(set) var isSettingsButtonSelected = false
    /// The highlighted button of the selected extension, or `nil` when its whole row is highlighted.
    private(set) var selectedExtensionButton: ExtensionButton?
    /// The extension whose permissions are shown below its row on the Extensions page.
    private(set) var listingIDShowingPermissions: String?

    @ObservationIgnored var onPresent: (() -> Void)?
    @ObservationIgnored var onDismiss: (() -> Void)?
    @ObservationIgnored var onOpenSettings: (() -> Void)?

    let applications: ApplicationIndex
    let extensions: ExtensionManager
    let clipboardHistory: ClipboardHistory
    let updater: Updater
    private let favorites: FavoritesStore
    private let calculations: CalculationSearch
    private let workspace: Workspace

    private let extensionResults: ExtensionResults
    private let clipboardResults: ClipboardResults
    /// Kept between keystrokes because looking up extension icons is slow.
    private var extensionCommands: [LauncherResult] = []
    private var extensionListings: [LauncherResult] = []

    init(
        favorites: FavoritesStore,
        applications: ApplicationIndex,
        calculations: CalculationSearch,
        clipboardHistory: ClipboardHistory,
        extensions: ExtensionManager,
        updater: Updater,
        workspace: Workspace
    ) {
        self.favorites = favorites
        self.applications = applications
        self.calculations = calculations
        self.clipboardHistory = clipboardHistory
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
        clipboardHistory.onChange = { [weak self] in
            guard let self, isShowingClipboardHistory else { return }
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

    var commandSession: ExtensionCommandSession? {
        if case .extensionCommand(let session) = page { return session }
        return nil
    }

    func prepareForPresentation() {
        show(.home)
        applications.refresh()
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

    /// Closes the permissions of an extension, leaves the open page, or dismisses the launcher when none is open.
    func goBack() {
        if listingIDShowingPermissions != nil {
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

    /// Whether the query is empty apart from spaces, so the home page shows favorites.
    var isQueryBlank: Bool {
        normalizedQuery.isEmpty
    }

    private func rebuildResults() {
        let previousListingID = selectedExtensionListing?.id
        results = switch page {
        case .home: isQueryBlank ? favoriteResults() : matchingResults()
        case .extensionCommand(let session): SearchMatcher.filtered(session.items, by: normalizedQuery)
        case .extensions: SearchMatcher.filtered(extensionListings, by: normalizedQuery)
        case .clipboardHistory: clipboardHistory.entries(matching: query).map(clipboardResults.result)
        }
        selectedIndex = min(selectedIndex, max(results.count - 1, 0))

        // Return must not press a button of an extension that took the place of the selected one.
        let listing = selectedExtensionListing
        if let selectedExtensionButton,
           listing?.id != previousListingID || !extensionButtons(of: listing).contains(selectedExtensionButton) {
            self.selectedExtensionButton = nil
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
    /// The highlighted result, or `nil` when the settings button is highlighted or there are no results.
    var selectedResult: LauncherResult? {
        guard !isSettingsButtonSelected, results.indices.contains(selectedIndex) else { return nil }
        return results[selectedIndex]
    }

    /// Moves through the results and then to the settings button below them.
    func moveSelection(by offset: Int) {
        guard offset != 0 else { return }
        selectedExtensionButton = nil
        guard !results.isEmpty else {
            if offset > 0 {
                isSettingsButtonSelected = true
            }
            return
        }

        let currentPosition = isSettingsButtonSelected ? results.count : selectedIndex
        let nextPosition = min(max(currentPosition + offset, 0), results.count)
        isSettingsButtonSelected = nextPosition == results.count
        selectedIndex = min(nextPosition, results.count - 1)
    }

    func selectResult(at index: Int) {
        guard results.indices.contains(index) else { return }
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

    @discardableResult
    func toggleFavoriteForSelection() -> Bool {
        guard !isShowingPage, let selectedResult, selectedResult.canBeFavorite else { return false }
        favorites.toggle(selectedResult.id)
        if isQueryBlank {
            rebuildResults()
        }
        return true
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

// MARK: - Running results

extension LauncherModel {
    func runSelected() {
        if isSettingsButtonSelected {
            openSettings()
        } else if let selectedExtensionButton, let listing = selectedExtensionListing {
            press(selectedExtensionButton, of: listing)
        } else if let selectedResult {
            run(selectedResult)
        }
    }

    /// Results that finish the task dismiss the launcher. The others open a page or update their own row.
    private func run(_ result: LauncherResult) {
        switch result.target {
        case .application(let url):
            workspace.openApplication(at: url)
            dismiss()
        case .url(let url):
            workspace.open(url)
            dismiss()
        case .extensionAction(let action):
            perform(action)
            dismiss()
        case .clipboardEntry(let entry):
            clipboardHistory.copy(entry.text, source: entry.source)
            dismiss()
        case .copy(let text):
            clipboardHistory.copy(text)
            dismiss()
        case .settings:
            openSettings()
        case .extensions:
            openExtensions()
        case .clipboardHistory:
            openClipboardHistory()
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

    /// Installs the update and relaunches Beacon, or opens the release page when Beacon cannot replace itself.
    func installUpdate() {
        if updater.canInstallUpdate {
            Task { await updater.installUpdate() }
        } else if let pageURL = updater.release?.pageURL {
            workspace.open(pageURL)
            dismiss()
        }
    }

    private func perform(_ action: ExtensionAction) {
        switch action {
        case .open(let target, let application):
            guard let url = ExtensionAction.url(forTarget: target) else { return }
            if let application {
                workspace.open(url, inApplication: application)
            } else {
                workspace.open(url)
            }
        }
    }

    /// Deletes the selected clipboard entry or uninstalls the selected extension, depending on the open page.
    func deleteSelected() {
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

// MARK: - Extensions

extension LauncherModel {
    var selectedExtensionListing: ExtensionManager.Listing? {
        guard case .extensionListing(let listing) = selectedResult?.target else { return nil }
        return listing
    }

    func togglePermissions(of listing: ExtensionManager.Listing) {
        listingIDShowingPermissions = listingIDShowingPermissions == listing.id ? nil : listing.id
    }

    /// Moves from the selected extension's row through its buttons and back. Returns whether the key was used.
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

    /// The buttons in the order they appear on screen.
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

        let manifest = installedExtension.manifest
        let icon = extensionResults.image(for: manifest.icon)
        let session = ExtensionCommandSession(command: command, manifest: manifest, icon: icon)
        show(.extensionCommand(session))

        Task {
            let outcome = await Task.detached(priority: .userInitiated) {
                Result { try ExtensionRuntime.runCommand(commandID, in: installedExtension) }
            }.value
            finish(session, with: outcome, extensionID: extensionID)
        }
    }

    private func finish(
        _ session: ExtensionCommandSession,
        with outcome: Result<[ExtensionItem], Error>,
        extensionID: String
    ) {
        // The person may have gone back or run another command in the meantime.
        guard commandSession?.id == session.id else { return }

        var session = session
        switch outcome {
        case .success(let items): session.items = extensionResults.items(items, fromExtension: extensionID)
        case .failure(let error): session.errorMessage = error.localizedDescription
        }
        session.isLoading = false
        page = .extensionCommand(session)
        rebuildResults()
    }

    /// Shows permissions that are new to the person first, and installs once they confirm while seeing them.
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
