import AppKit
import SwiftUI

/// An extension on the Extensions page, with buttons to show its permissions and to install, update, and uninstall it.
struct ExtensionListingRow: View {
    let listing: ExtensionManager.Listing
    let icon: NSImage?
    let symbolName: String
    let isSelected: Bool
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
                // The permissions have the button themselves while they wait for a confirmation.
                let isConfirming = isShowingPermissions && listing.needsApproval
                if isUpdateAvailable, !isConfirming {
                    Button("Update", action: onInstall)
                        .accessibilityIdentifier("updateExtensionButton")
                }
                if listing.isInstalled {
                    Button("Uninstall", action: onUninstall)
                        .accessibilityIdentifier("uninstallExtensionButton")
                } else if !isConfirming {
                    Button("Install", action: onInstall)
                        .accessibilityIdentifier("installExtensionButton")
                }
            }
        }
        .buttonStyle(BeaconButtonStyle(scheme: scheme))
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
        return Button(action: onTogglePermissions) {
            HStack(spacing: 6) {
                Image(systemName: isShowingPermissions ? "lock.shield.fill" : "lock.shield")
                if asksForMore {
                    Text("New permissions")
                }
            }
            .foregroundStyle(
                asksForMore || isShowingPermissions ? Color.beaconAccent(scheme) : Color.beaconInk(scheme)
            )
        }
        .help(isShowingPermissions ? "Hide permissions (⌘I)" : "Show permissions (⌘I)")
        .accessibilityLabel(asksForMore ? "New permissions" : "Permissions")
        .accessibilityValue(isShowingPermissions ? "Shown" : "Hidden")
        .accessibilityIdentifier("extensionPermissionsButton")
    }
}
