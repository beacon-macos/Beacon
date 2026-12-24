import AppKit

/// Something other than opening that can be done with a result. ⌘K lists the options of the selected one.
///
/// Each feature creates the options of its own results in its `…Results.swift` file.
struct ResultOption: Hashable {
    enum Action: Hashable {
        case toggleFavorite
        case showInFinder(URL)
        case copy(String)
        case moveToTrash(URL)
        case removeClipboardEntry(ClipboardHistory.Entry)
        case installExtension(ExtensionManager.Listing)
        case togglePermissions(ExtensionManager.Listing)
        case uninstallExtension(id: String)
        case extensionAction(ExtensionAction)
        case openFolder(URL, application: String)
        case leaveTerminal
        case stopTerminalProgram
        case clearTerminal
        case newSavedCommand(String)
        case deleteSavedCommand(String)
    }

    let title: String
    let symbolName: String
    var icon: NSImage?
    var isDestructive = false
    /// Replaces the title after the first press, so the option runs only when it is chosen again.
    var confirmationTitle: String?
    let action: Action
}

extension ResultOption {
    static func toggleFavorite(isFavorite: Bool) -> ResultOption {
        ResultOption(
            title: isFavorite ? "Remove from Favorites" : "Add to Favorites",
            symbolName: isFavorite ? "star.slash" : "star",
            action: .toggleFavorite
        )
    }

    /// What can be done with any file, folder, or address, whichever feature found it.
    static func options(for url: URL) -> [ResultOption] {
        guard url.isFileURL else {
            return [ResultOption(title: "Copy Link", symbolName: "link", action: .copy(url.absoluteString))]
        }
        return [
            ResultOption(title: "Show in Finder", symbolName: "folder", action: .showInFinder(url)),
            ResultOption(title: "Copy Path", symbolName: "doc.on.doc", action: .copy(url.path))
        ]
    }
}

/// The open list of options and the one that Return chooses.
struct ResultOptionsMenu {
    let result: LauncherResult
    /// Never empty.
    let options: [ResultOption]
    private(set) var selectedIndex = 0
    /// Whether the selected option was chosen once and waits to be chosen again.
    private(set) var isConfirming = false

    init?(result: LauncherResult, options: [ResultOption]) {
        guard !options.isEmpty else { return nil }
        self.result = result
        self.options = options
    }

    var selectedOption: ResultOption {
        options[selectedIndex]
    }

    mutating func moveSelection(by offset: Int) {
        select(min(max(selectedIndex + offset, 0), options.count - 1))
    }

    mutating func select(_ index: Int) {
        guard options.indices.contains(index), index != selectedIndex else { return }
        selectedIndex = index
        isConfirming = false
    }

    /// Returns the action to perform, or `nil` when the option asks for a confirmation first.
    mutating func chooseSelectedOption() -> ResultOption.Action? {
        if selectedOption.confirmationTitle != nil, !isConfirming {
            isConfirming = true
            return nil
        }
        return selectedOption.action
    }
}
