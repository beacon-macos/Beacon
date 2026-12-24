import SwiftUI

struct ExtensionSettingsSection: View {
    let model: SettingsModel

    var body: some View {
        SettingsRow(
            title: "Manage extensions",
            detail: "Browse, install, update, and remove extensions in the launcher.",
            scheme: model.scheme
        ) {
            Button("Manage Extensions") { model.activate(.manageExtensions) }
                .buttonStyle(BeaconButtonStyle(scheme: model.scheme))
                .accessibilityIdentifier("manageExtensionsButton")
                .settingsControl(.manageExtensions, in: model)
        }
    }
}
