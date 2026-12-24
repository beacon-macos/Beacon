import SwiftUI

/// Says where extensions come from and what the selected one may do, and shows errors, above the list on the
/// Extensions page.
struct ExtensionsNotice: View {
    let extensions: ExtensionManager
    let selectedListing: ExtensionManager.Listing?
    /// The empty list explains a failed catalog itself.
    let showsCatalogError: Bool
    let scheme: ColorScheme
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("Extensions come from")
                Link(
                    ExtensionManager.repositoryName,
                    destination: URL(string: "https://github.com/\(ExtensionManager.repositoryName)")!
                )
                Text("and can use only what they list here.")
            }
            .font(.beacon(10.5))
            .foregroundStyle(Color.beaconMuted(scheme))
            .tint(Color.beaconAccent(scheme))

            if let selectedListing {
                VStack(alignment: .leading, spacing: 2) {
                    Text(permissionsTitle(for: selectedListing))
                    ForEach(selectedListing.permissions.summary, id: \.self) { line in
                        Text("– " + line)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.beacon(10.5))
                .foregroundStyle(Color.beaconInk(scheme))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("extensionPermissions")
            }

            if let errorMessage = extensions.errorMessage {
                BeaconErrorMessage(message: errorMessage, scheme: scheme)
            } else if showsCatalogError, let errorMessage = extensions.catalogState.errorMessage {
                HStack(spacing: 12) {
                    BeaconErrorMessage(message: errorMessage, scheme: scheme)
                    Button("Try Again", action: onRetry)
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extensionsNotice")
    }

    private func permissionsTitle(for listing: ExtensionManager.Listing) -> String {
        extensions.isUpdateAvailable(for: listing.id)
            ? "After the update, \(listing.name):"
            : "\(listing.name):"
    }
}
