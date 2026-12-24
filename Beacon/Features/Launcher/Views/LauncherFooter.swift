import SwiftUI

/// The keys that work on the open page, and the settings button.
struct LauncherFooter: View {
    let model: LauncherModel
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 18) {
            hints
            if model.isShowingPage {
                KeyHint("esc", action: "back", scheme: scheme)
            }
            Spacer()
            settingsButton
        }
        .font(.beacon(11))
        .padding(.leading, 14)
        .frame(height: 34)
    }

    @ViewBuilder
    private var hints: some View {
        switch model.page {
        case .home:
            KeyHint("↩", action: returnAction, scheme: scheme)
            KeyHint("⌘", "K", action: "favorite", scheme: scheme)
        case .extensionCommand:
            KeyHint("↩", action: returnAction, scheme: scheme)
        case .extensions:
            if let listing = model.selectedExtensionListing {
                if let installAction = installAction(for: listing) {
                    KeyHint("↩", action: installAction, scheme: scheme)
                }
                if listing.isInstalled {
                    KeyHint("⌘", "⌫", action: "uninstall", scheme: scheme)
                }
            }
        case .clipboardHistory:
            if !model.results.isEmpty {
                KeyHint("↩", action: returnAction, scheme: scheme)
                KeyHint("⌘", "⌫", action: "delete", scheme: scheme)
            }
        }
    }

    private var settingsButton: some View {
        Button(action: model.openSettings) {
            Text("settings")
                .foregroundStyle(
                    model.isSettingsButtonSelected ? Color.beaconCanvas(scheme) : Color.beaconMuted(scheme)
                )
                .padding(.horizontal, 14)
                .frame(maxHeight: .infinity)
                .background(model.isSettingsButtonSelected ? Color.beaconAccent(scheme) : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("openSettingsButton")
        .accessibilityAddTraits(model.isSettingsButtonSelected ? .isSelected : [])
    }

    private var returnAction: String {
        switch model.selectedResult?.target {
        case .copy, .clipboardEntry: "copy"
        case .reloadExchangeRates: "try again"
        case .checkForUpdates: "check"
        case .update: model.updater.canInstallUpdate ? "update" : "download"
        default: "open"
        }
    }

    private func installAction(for listing: ExtensionManager.Listing) -> String? {
        if !listing.isInstalled { return "install" }
        return model.extensions.isUpdateAvailable(for: listing.id) ? "update" : nil
    }
}
