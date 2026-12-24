import AppKit

/// Opens, shows, and deletes applications and files and looks up their icons, so features do not depend on `NSWorkspace` directly.
@MainActor
protocol Workspace {
    func open(_ url: URL)
    /// Opens the URL in the given application, or shows it in the Finder when that application is not installed.
    /// The default application is not a safe substitute: it can run the file, as Terminal does with shell scripts.
    func open(_ url: URL, inApplication bundleIdentifier: String)
    func openApplication(at url: URL)
    func showInFinder(_ url: URL)
    func moveToTrash(_ url: URL) async throws
    func icon(forFile path: String) -> NSImage
    func icon(forApplication bundleIdentifier: String) -> NSImage?
    /// The name shown in the Finder, or `nil` when the application is not installed.
    func name(ofApplication bundleIdentifier: String) -> String?
}

struct SystemWorkspace: Workspace {
    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func open(_ url: URL, inApplication bundleIdentifier: String) {
        guard let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            showInFinder(url)
            return
        }
        NSWorkspace.shared.open(
            [url],
            withApplicationAt: applicationURL,
            configuration: NSWorkspace.OpenConfiguration(),
            completionHandler: nil
        )
    }

    func openApplication(at url: URL) {
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    func showInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Works like the Finder: macOS asks for a password when the file belongs to another user.
    func moveToTrash(_ url: URL) async throws {
        _ = try await NSWorkspace.shared.recycle([url])
    }

    func icon(forFile path: String) -> NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    func icon(forApplication bundleIdentifier: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier).map { icon(forFile: $0.path) }
    }

    func name(ofApplication bundleIdentifier: String) -> String? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
            .map { FileManager.default.displayName(atPath: $0.path) }
            .map { $0.hasSuffix(".app") ? String($0.dropLast(4)) : $0 }
    }
}
