import SwiftUI

struct ExtensionSettingsSection: View {
    let scheme: ColorScheme
    let onManageExtensions: () -> Void

    var body: some View {
        SettingsSection(title: "Extensions", scheme: scheme) {
            SettingsRow(
                title: "Manage extensions",
                detail: "Browse, install, update, and remove extensions in the launcher.",
                scheme: scheme
            ) {
                Button("Manage Extensions", action: onManageExtensions)
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    .accessibilityIdentifier("manageExtensionsButton")
            }
        }
    }
}
