import AppKit

struct ExtensionCommandSession: Identifiable {
    let id = UUID()
    let installedExtension: InstalledExtension
    let commandID: String
    let isLive: Bool
    let liveDelay: Duration
    let extensionName: String
    let title: String
    let placeholder: String
    let icon: NSImage?
    let symbolName: String
    var items: [LauncherResult] = []
    var isLoading: Bool
    /// Whether the typed text has not been used yet, because the person runs live commands with Return.
    var isWaitingForReturn = false
    var errorMessage: String?
    /// Whether the person has used a result, so there is nothing to come back to.
    var isFinished = false

    init(command: ExtensionManifest.Command, installedExtension: InstalledExtension, icon: NSImage?) {
        let manifest = installedExtension.manifest
        self.installedExtension = installedExtension
        commandID = command.id
        isLive = command.live ?? false
        liveDelay = .seconds(command.liveDelay ?? 0.6)
        // A live command waits for the person to type.
        isLoading = !isLive
        extensionName = manifest.name
        title = command.title
        placeholder = command.placeholder ?? "Search \(command.title)"
        self.icon = icon
        symbolName = manifest.icon?.symbol ?? ExtensionResults.defaultSymbolName
    }
}
