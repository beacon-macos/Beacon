import AppKit

/// Opens applications and files and looks up their icons, so features do not depend on `NSWorkspace` directly.
@MainActor
protocol Workspace {
    func open(_ url: URL)
    /// Opens the URL in the given application, or shows it in the Finder when that application is not installed.
    /// The default application is not a safe substitute: it can run the file, as Terminal does with shell scripts.
    func open(_ url: URL, inApplication bundleIdentifier: String)
    func openApplication(at url: URL)
    func icon(forFile path: String) -> NSImage
    func icon(forApplication bundleIdentifier: String) -> NSImage?
}

struct SystemWorkspace: Workspace {
    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func open(_ url: URL, inApplication bundleIdentifier: String) {
        guard let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            NSWorkspace.shared.activateFileViewerSelecting([url])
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

    func icon(forFile path: String) -> NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    func icon(forApplication bundleIdentifier: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier).map { icon(forFile: $0.path) }
    }
}
