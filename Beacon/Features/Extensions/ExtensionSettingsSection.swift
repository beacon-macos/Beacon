import SwiftUI

struct ExtensionSettingsSection: View {
    let model: SettingsModel

    private var scheme: ColorScheme {
        model.scheme
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsRow(
                title: "Manage extensions",
                detail: "Browse, install, update, and remove extensions in the launcher.",
                scheme: scheme
            ) {
                Button("Manage Extensions") { model.activate(.manageExtensions) }
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    .accessibilityIdentifier("manageExtensionsButton")
                    .settingsControl(.manageExtensions, in: model)
            }
            ForEach(model.extensionsWithSettings) { installedExtension in
                BeaconRule(scheme: scheme)
                row(for: installedExtension)
            }
        }
    }

    private func row(for installedExtension: InstalledExtension) -> some View {
        SettingsRow(
            title: installedExtension.manifest.name,
            detail: model.extensions.settings.isComplete(for: installedExtension)
                ? installedExtension.manifest.description
                : "Finish its settings to use it.",
            scheme: scheme
        ) {
            Button("Settings") { model.activate(.extensionSettings(id: installedExtension.id)) }
                .buttonStyle(BeaconButtonStyle(scheme: scheme))
                .accessibilityLabel("\(installedExtension.manifest.name) settings")
                .accessibilityIdentifier("extensionSettingsButton-\(installedExtension.id)")
                .settingsControl(.extensionSettings(id: installedExtension.id), in: model)
        }
    }
}
