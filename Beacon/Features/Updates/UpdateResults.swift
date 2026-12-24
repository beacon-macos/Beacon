import Foundation

extension LauncherResult {
    /// Offers the available update, or a command that checks for one.
    static func update(from updater: Updater) -> LauncherResult {
        guard let release = updater.release else {
            return LauncherResult(
                id: LauncherResultID.update,
                title: "Check for Updates",
                subtitle: checkStatus(of: updater),
                symbolName: "arrow.trianglehead.2.clockwise",
                tint: .green,
                target: .checkForUpdates
            )
        }
        return LauncherResult(
            id: LauncherResultID.update,
            title: "Beacon \(release.version) is available",
            subtitle: installStatus(of: updater),
            symbolName: "arrow.down.circle.fill",
            tint: .green,
            target: .update
        )
    }

    private static func checkStatus(of updater: Updater) -> String {
        if updater.isChecking { return "Checking for a newer version…" }
        if updater.checkErrorMessage != nil { return "Couldn’t check for updates. Press Return to try again." }
        if updater.lastCheckDate != nil { return "Beacon \(updater.currentVersion) is the latest version" }
        return "Look for a newer version of Beacon"
    }

    private static func installStatus(of updater: Updater) -> String {
        switch updater.phase {
        case .idle where updater.canInstallUpdate: "Press Return to update and relaunch Beacon"
        case .idle: "Press Return to download it from GitHub"
        case .downloading: "Downloading the update…"
        case .ready: "Press Return to relaunch Beacon and finish the update"
        case .installed: "Relaunching Beacon…"
        case .failed: "Couldn’t install the update. Press Return to download it from GitHub."
        }
    }
}
