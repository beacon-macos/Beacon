import Foundation
import Observation

@MainActor
@Observable
final class ExtensionListingControls {
    private(set) var listingIDShowingPermissions: String?

    private let extensions: ExtensionManager

    init(extensions: ExtensionManager) {
        self.extensions = extensions
    }

    func buttons(of listing: ExtensionManager.Listing?) -> [ExtensionButton] {
        guard let listing, !isBusy(listing) else { return [] }
        guard listing.isInstalled else { return [.permissions, .install] }
        guard extensions.isUpdateAvailable(for: listing.id) else { return [.permissions, .uninstall] }
        let isConfirming = listing.needsApproval && isShowingPermissions(of: listing)
        return isConfirming ? [.permissions, .uninstall, .install] : [.permissions, .install, .uninstall]
    }

    func togglePermissions(of listing: ExtensionManager.Listing) {
        listingIDShowingPermissions = isShowingPermissions(of: listing) ? nil : listing.id
    }

    func hidePermissions() {
        listingIDShowingPermissions = nil
    }

    func startInstallation(of listing: ExtensionManager.Listing) -> Bool {
        guard !listing.isInstalled || extensions.isUpdateAvailable(for: listing.id) else { return false }
        if listing.needsApproval, !isShowingPermissions(of: listing) {
            listingIDShowingPermissions = listing.id
            return false
        }
        hidePermissions()
        Task { await extensions.install(listing.id) }
        return true
    }

    func uninstall(_ listing: ExtensionManager.Listing) -> Bool {
        guard listing.isInstalled, !isBusy(listing) else { return false }
        extensions.uninstall(listing.id)
        return true
    }

    private func isShowingPermissions(of listing: ExtensionManager.Listing) -> Bool {
        listingIDShowingPermissions == listing.id
    }

    private func isBusy(_ listing: ExtensionManager.Listing) -> Bool {
        extensions.busyExtensionIDs.contains(listing.id)
    }
}
