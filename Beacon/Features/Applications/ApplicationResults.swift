import Foundation

extension LauncherResult {
    static func application(_ application: IndexedApplication) -> LauncherResult {
        LauncherResult(
            id: "app:\(application.id)",
            title: application.name,
            subtitle: "Application",
            symbolName: "app",
            tint: .blue,
            icon: application.icon,
            target: .application(application.url)
        )
    }
}

enum ApplicationResults {
    static func options(for url: URL) -> [ResultOption] {
        let options = ResultOption.options(for: url)
        guard canMoveToTrash(url) else { return options }
        return options + [
            ResultOption(
                title: "Move to Trash",
                symbolName: "trash",
                isDestructive: true,
                confirmationTitle: "Confirm Move to Trash",
                action: .moveToTrash(url)
            )
        ]
    }

    /// macOS protects its own applications, including Safari, which is only a link in `/Applications`.
    static func canMoveToTrash(_ url: URL, beaconURL: URL = Bundle.main.bundleURL) -> Bool {
        let path = url.resolvingSymlinksInPath().path
        return !path.hasPrefix("/System/") && path != beaconURL.resolvingSymlinksInPath().path
    }
}
