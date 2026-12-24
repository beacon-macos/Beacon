import SwiftUI

struct UpdateSettingsSection: View {
    @Bindable var updater: Updater
    let scheme: ColorScheme
    let onInstallUpdate: () -> Void

    var body: some View {
        SettingsSection(title: "Updates", scheme: scheme) {
            SettingsRow(
                title: "Install updates automatically",
                detail: "Download new versions from GitHub and relaunch Beacon while you aren’t using it. When this is off, a new version appears as the last result in the launcher.",
                scheme: scheme
            ) {
                Toggle("Install updates automatically", isOn: $updater.automaticallyInstallsUpdates)
                    .labelsHidden()
                    .toggleStyle(BeaconToggleStyle(scheme: scheme))
                    .accessibilityIdentifier("automaticUpdatesToggle")
            }

            BeaconRule(scheme: scheme)

            SettingsRow(title: statusTitle, detail: statusDetail, scheme: scheme) {
                statusControl
            }
        }
    }

    @ViewBuilder
    private var statusControl: some View {
        if updater.isChecking || [.downloading, .installed].contains(updater.phase) {
            ProgressView()
                .controlSize(.small)
        } else if updater.release != nil {
            Button(updater.canInstallUpdate ? "Update Now" : "Download", action: onInstallUpdate)
                .buttonStyle(BeaconButtonStyle(scheme: scheme))
                .accessibilityIdentifier("installUpdateButton")
        } else {
            Button("Check Now") {
                Task { await updater.checkForUpdates() }
            }
            .buttonStyle(BeaconButtonStyle(scheme: scheme))
            .accessibilityIdentifier("checkForUpdatesButton")
        }
    }

    private var statusTitle: String {
        guard let release = updater.release else { return "Check for updates" }
        return "Beacon \(release.version) is available"
    }

    private var statusDetail: String {
        if updater.release != nil {
            switch updater.phase {
            case .idle where updater.canInstallUpdate:
                return "Update now to relaunch Beacon with the new version."
            case .idle:
                return "Beacon can’t replace itself where it is installed, so download the new version from GitHub."
            case .downloading:
                return "Downloading the update…"
            case .ready:
                return "The update is downloaded and installs when Beacon relaunches."
            case .installed:
                return "Relaunching Beacon…"
            case .failed(let message):
                return "Couldn’t install the update. \(message)"
            }
        }
        if updater.isChecking { return "Checking for a newer version…" }
        if let message = updater.checkErrorMessage { return "Couldn’t check for updates. \(message)" }
        if let lastCheckDate = updater.lastCheckDate {
            return "Beacon is up to date. Last checked \(lastCheckDate.formatted(.relative(presentation: .named)))."
        }
        return "Beacon looks for new versions on GitHub every few hours."
    }
}
