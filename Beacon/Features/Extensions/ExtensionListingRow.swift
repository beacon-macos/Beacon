import AppKit
import SwiftUI

/// An extension on the Extensions page, with buttons to show its permissions and to install, update, and uninstall it.
struct ExtensionListingRow: View {
    let listing: ExtensionManager.Listing
    let icon: NSImage?
    let symbolName: String
    let isSelected: Bool
    /// The button that Return presses, or `nil` when it acts on the row.
    let selectedButton: ExtensionButton?
    let isBusy: Bool
    let isUpdateAvailable: Bool
    let isShowingPermissions: Bool
    let scheme: ColorScheme
    let onPointerMove: () -> Void
    let onSelect: () -> Void
    let onTogglePermissions: () -> Void
    let onInstall: () -> Void
    let onUninstall: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ResultIcon(icon: icon, symbolName: symbolName, tint: .blue, scheme: scheme)

            RowText(title: listing.name, note: listing.version, detail: listing.description, scheme: scheme)

            Spacer(minLength: 12)

            if isBusy {
                ProgressView()
                    .controlSize(.small)
            } else {
                if listing.isInstalled {
                    BeaconTag(title: "installed", scheme: scheme)
                }
                permissionsButton
                    .modifier(ButtonSelection(isSelected: selectedButton == .permissions, scheme: scheme))
                // The permissions have the button themselves while they wait for a confirmation.
                let isConfirming = isShowingPermissions && listing.needsApproval
                if isUpdateAvailable, !isConfirming {
                    Button("Update", action: onInstall)
                        .modifier(ButtonSelection(isSelected: selectedButton == .install, scheme: scheme))
                        .accessibilityIdentifier("updateExtensionButton")
                }
                if listing.isInstalled {
                    Button("Uninstall", action: onUninstall)
                        .modifier(ButtonSelection(isSelected: selectedButton == .uninstall, scheme: scheme))
                        .accessibilityIdentifier("uninstallExtensionButton")
                } else if !isConfirming {
                    Button("Install", action: onInstall)
                        .modifier(ButtonSelection(isSelected: selectedButton == .install, scheme: scheme))
                        .accessibilityIdentifier("installExtensionButton")
                }
            }
        }
        .modifier(RowChrome(isSelected: isSelected, scheme: scheme))
        .onTapGesture(perform: onSelect)
        .onContinuousHover { phase in
            if case .active = phase {
                onPointerMove()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("extensionListing")
    }

    /// Says so when the update asks for more than the installed version, because that is easy to miss.
    private var permissionsButton: some View {
        let asksForMore = !listing.addedPermissions.isEmpty
        let color = if selectedButton == .permissions {
            Color.beaconCanvas(scheme)
        } else {
            asksForMore || isShowingPermissions ? Color.beaconAccent(scheme) : Color.beaconInk(scheme)
        }
        return Button(action: onTogglePermissions) {
            HStack(spacing: 6) {
                Image(systemName: isShowingPermissions ? "lock.shield.fill" : "lock.shield")
                if asksForMore {
                    Text("New permissions")
                }
            }
            .foregroundStyle(color)
        }
        .help(isShowingPermissions ? "Hide permissions" : "Show permissions")
        .accessibilityLabel(asksForMore ? "New permissions" : "Permissions")
        .accessibilityValue(isShowingPermissions ? "Shown" : "Hidden")
        .accessibilityIdentifier("extensionPermissionsButton")
    }
}

/// Fills the button that the arrow keys have reached.
private struct ButtonSelection: ViewModifier {
    let isSelected: Bool
    let scheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .buttonStyle(BeaconButtonStyle(isSelected: isSelected, scheme: scheme))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
