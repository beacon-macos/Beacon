import AppKit

/// Turns copied texts into launcher results with the icon of the application they came from.
@MainActor
final class ClipboardResults {
    private let workspace: Workspace
    private var iconsByBundleIdentifier: [String: NSImage] = [:]

    init(workspace: Workspace) {
        self.workspace = workspace
    }

    func result(for entry: ClipboardHistory.Entry) -> LauncherResult {
        let date = entry.date.formatted(.relative(presentation: .named))
        return LauncherResult(
            id: "clipboard:\(entry.id.uuidString)",
            title: ClipboardHistory.preview(of: entry.text),
            subtitle: entry.source.map { "\($0.name) · \(date)" } ?? date,
            symbolName: "doc.plaintext",
            tint: .sand,
            icon: icon(for: entry.source),
            target: .clipboardEntry(entry)
        )
    }

    static func options(for entry: ClipboardHistory.Entry) -> [ResultOption] {
        [ResultOption(title: "Delete", symbolName: "trash", isDestructive: true, action: .removeClipboardEntry(entry))]
    }

    private func icon(for source: ClipboardHistory.Source?) -> NSImage? {
        guard let bundleIdentifier = source?.bundleIdentifier else { return nil }
        if let icon = iconsByBundleIdentifier[bundleIdentifier] { return icon }
        let icon = workspace.icon(forApplication: bundleIdentifier)
        iconsByBundleIdentifier[bundleIdentifier] = icon
        return icon
    }
}
