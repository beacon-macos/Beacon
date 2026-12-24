/// A button of an extension's row that the arrow keys can reach.
enum ExtensionButton {
    case permissions
    /// Installs the extension or its update. Moves below the permissions while they wait for a confirmation.
    case install
    case uninstall
}
