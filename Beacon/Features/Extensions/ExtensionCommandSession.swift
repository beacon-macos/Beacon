import AppKit

/// A running extension command whose items are shown in place of the regular results.
struct ExtensionCommandSession: Identifiable {
    let id = UUID()
    let extensionName: String
    let title: String
    let placeholder: String
    let icon: NSImage?
    let symbolName: String
    var items: [LauncherResult] = []
    var isLoading = true
    var errorMessage: String?

    init(command: ExtensionManifest.Command, manifest: ExtensionManifest, icon: NSImage?) {
        extensionName = manifest.name
        title = command.title
        placeholder = command.placeholder ?? "Search \(command.title)"
        self.icon = icon
        symbolName = manifest.icon?.symbol ?? ExtensionResults.defaultSymbolName
    }
}
