import SwiftUI

struct LauncherFooter: View {
    @State private var isSettingsButtonHovered = false
    let model: LauncherModel
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 18) {
            if let menu = model.optionsMenu {
                KeyHint("↩", action: menu.isConfirming ? "confirm" : "choose", scheme: scheme)
                KeyHint("esc", action: "close", scheme: scheme)
            } else {
                hints
                if model.hasOptionsForSelection {
                    KeyHint("⌘", "K", action: "options", scheme: scheme)
                }
                // A program that runs in the terminal gets Escape.
                if model.isShowingPage, model.terminalSession?.programName == nil {
                    KeyHint("esc", action: model.listingIDShowingPermissions == nil ? "back" : "close", scheme: scheme)
                }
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
        case .home, .extensionCommand:
            KeyHint("↩", action: returnAction, scheme: scheme)
        case .extensions:
            if let listing = model.selectedExtensionListing {
                if let returnAction = returnAction(for: listing) {
                    KeyHint("↩", action: returnAction, scheme: scheme)
                }
                if listing.isInstalled {
                    KeyHint("⌘", "⌫", action: "uninstall", scheme: scheme)
                }
            }
        case .newSavedCommand:
            if !model.results.isEmpty {
                KeyHint("↩", action: returnAction, scheme: scheme)
            }
        case .clipboardHistory:
            if !model.results.isEmpty {
                KeyHint("↩", action: returnAction, scheme: scheme)
                KeyHint("⌘", "⌫", action: "delete", scheme: scheme)
            }
        case .terminal(let session):
            if session.programName == nil {
                KeyHint("↩", action: "run", scheme: scheme)
                KeyHint("tab", action: "complete", scheme: scheme)
            }
        }
    }

    private var settingsButton: some View {
        Button(action: model.openSettings) {
            Text("settings")
                .foregroundStyle(
                    isSettingsButtonHighlighted ? Color.beaconCanvas(scheme) : Color.beaconMuted(scheme)
                )
                .padding(.horizontal, 14)
                .frame(maxHeight: .infinity)
                .background(isSettingsButtonHighlighted ? Color.beaconAccent(scheme) : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isSettingsButtonHovered = $0 }
        // Hiding the panel under the pointer may not end the hover, so each presentation starts without it.
        .onReceive(NotificationCenter.default.publisher(for: .beaconDidShow)) { _ in
            isSettingsButtonHovered = false
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("openSettingsButton")
        .accessibilityAddTraits(model.isSettingsButtonSelected ? .isSelected : [])
    }

    private var isSettingsButtonHighlighted: Bool {
        model.isSettingsButtonSelected || isSettingsButtonHovered
    }

    private var returnAction: String {
        if model.commandSession?.isWaitingForReturn == true { return "run" }
        return switch model.selectedResult?.target {
        case .copy: "copy"
        case .clipboardEntry(let entry): entry.image == nil || model.imagePreview != nil ? "paste" : "view"
        case .extensionItem(let item): returnAction(for: item.action)
        case .savedCommand: "run"
        case .saveCommand: "save"
        case .reloadExchangeRates: "try again"
        case .checkForUpdates: "check"
        case .update: model.updater.canInstallUpdate ? "update" : "download"
        default: "open"
        }
    }

    private func returnAction(for action: ExtensionAction) -> String {
        switch action {
        case .open: "open"
        case .copy: "copy"
        case .paste: "paste"
        }
    }

    private func returnAction(for listing: ExtensionManager.Listing) -> String? {
        switch model.selectedExtensionButton {
        case .permissions:
            return model.listingIDShowingPermissions == listing.id ? "hide permissions" : "show permissions"
        case .uninstall:
            return "uninstall"
        case .install, nil:
            if !listing.isInstalled { return "install" }
            return model.extensions.isUpdateAvailable(for: listing.id) ? "update" : nil
        }
    }
}
