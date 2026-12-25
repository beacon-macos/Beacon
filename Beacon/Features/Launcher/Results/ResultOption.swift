import AppKit

struct ResultOption: Hashable {
    enum Action: Hashable {
        case toggleFavorite
        case showInFinder(URL)
        case copy(String)
        case moveToTrash(URL)
        case pasteClipboardEntry(ClipboardHistory.Entry)
        case copyClipboardEntry(ClipboardHistory.Entry)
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
        case openExtensionSettings(id: String)
    }

    let title: String
    let symbolName: String
    var icon: NSImage?
    var isDestructive = false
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

struct ResultOptionsMenu {
    let result: LauncherResult
    /// Never empty.
    let options: [ResultOption]
    private(set) var selectedIndex = 0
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

    mutating func chooseSelectedOption() -> ResultOption.Action? {
        if selectedOption.confirmationTitle != nil, !isConfirming {
            isConfirming = true
            return nil
        }
        return selectedOption.action
    }
}
