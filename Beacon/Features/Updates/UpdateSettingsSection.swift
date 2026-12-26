import SwiftUI

struct UpdateSettingsSection: View {
    let model: SettingsModel

    private var scheme: ColorScheme {
        model.scheme
    }

    private var updater: Updater {
        model.updater
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(
                title: "Install updates automatically",
                detail: "Download new versions from GitHub and relaunch Beacon while you aren’t using it. When this is off, a new version appears as the last result in the launcher.",
                scheme: scheme
            ) {
                Toggle("Install updates automatically", isOn: Bindable(updater).automaticallyInstallsUpdates)
                    .labelsHidden()
                    .toggleStyle(BeaconToggleStyle(scheme: scheme))
                    .accessibilityIdentifier("automaticUpdatesToggle")
                    .settingsControl(.automaticUpdates, in: model)
            }

            BeaconRule(scheme: scheme)

            SettingsRow(title: statusTitle, detail: statusDetail, scheme: scheme) {
                statusControl
            }
        }
    }

    @ViewBuilder
    private var statusControl: some View {
        if updater.isBusy {
            ProgressView()
                .controlSize(.small)
        } else if updater.release != nil {
            Button(updater.canInstallUpdate ? "Update Now" : "Download") { model.activate(.update) }
                .buttonStyle(BeaconButtonStyle(scheme: scheme))
                .accessibilityIdentifier("installUpdateButton")
                .settingsControl(.update, in: model)
        } else {
            Button("Check Now") { model.activate(.update) }
                .buttonStyle(BeaconButtonStyle(scheme: scheme))
                .accessibilityIdentifier("checkForUpdatesButton")
                .settingsControl(.update, in: model)
        }
    }

    private var statusTitle: String {
        guard let release = updater.release else { return "Check for updates" }
        return "Beacon \(release.version) is available"
    }

    private var statusDetail: String {
        updater.release == nil ? checkDetail : installDetail
    }

    private var checkDetail: String {
        if updater.isChecking { return "Checking for a newer version…" }
        if let message = updater.checkErrorMessage { return "Couldn’t check for updates. \(message)" }
        if let lastCheckDate = updater.lastCheckDate {
            return "Beacon is up to date. Last checked \(lastCheckDate.formatted(.relative(presentation: .named)))."
        }
        return "Beacon looks for new versions on GitHub every few hours."
    }

    private var installDetail: String {
        switch updater.phase {
        case .idle where updater.canInstallUpdate:
            "Update now to relaunch Beacon with the new version."
        case .idle:
            "Beacon can’t replace itself where it is installed, so download the new version from GitHub."
        case .downloading:
            "Downloading the update…"
        case .ready:
            "The update is downloaded and installs when Beacon relaunches."
        case .installed:
            "Relaunching Beacon…"
        case .failed(let message):
            "Couldn’t install the update. \(message)"
        }
    }
}
