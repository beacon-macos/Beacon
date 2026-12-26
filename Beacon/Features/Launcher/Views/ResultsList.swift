import AppKit
import SwiftUI

struct ResultsList: View {
    let model: LauncherModel
    let scheme: ColorScheme
    /// Rows appearing under a pointer that has not moved must not take the selection from the keyboard.
    @State private var lastPointerLocation: NSPoint?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
                        VStack(spacing: 0) {
                            row(for: result, at: index)
                        }
                        .id(result.id)
                    }
                }
                .padding(.vertical, 6)
            }
            .onChange(of: model.selectedIndex) { _, index in
                guard model.results.indices.contains(index) else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(model.results[index].id, anchor: .center)
                }
            }
            .onChange(of: model.listingIDShowingPermissions) { _, listingID in
                guard listingID != nil, model.results.indices.contains(model.selectedIndex) else { return }
                proxy.scrollTo(model.results[model.selectedIndex].id)
            }
        }
        .onChange(of: model.query, initial: true) { _, _ in
            lastPointerLocation = NSEvent.mouseLocation
        }
    }

    @ViewBuilder
    private func row(for result: LauncherResult, at index: Int) -> some View {
        let isSelected = result.id == model.selectedResult?.id
        if case .extensionListing(let listing) = result.target {
            extensionListingRow(for: listing, result: result, at: index, isSelected: isSelected)
        } else {
            ResultRow(
                result: result,
                isSelected: isSelected,
                isFavorite: model.isFavorite(result),
                scheme: scheme,
                onPointerMove: { selectFromPointer(index) },
                onRun: {
                    model.selectResult(at: index)
                    model.runSelected()
                }
            )
            .accessibilityIdentifier(accessibilityIdentifier(for: result))
        }
    }

    @ViewBuilder
    private func extensionListingRow(
        for listing: ExtensionManager.Listing,
        result: LauncherResult,
        at index: Int,
        isSelected: Bool
    ) -> some View {
        let isShowingPermissions = model.listingIDShowingPermissions == listing.id
        let selectedButton = isSelected ? model.selectedExtensionButton : nil
        ExtensionListingRow(
            listing: listing,
            icon: result.icon,
            symbolName: result.symbolName,
            isSelected: isSelected,
            selectedButton: selectedButton,
            isBusy: model.extensions.busyExtensionIDs.contains(listing.id),
            isUpdateAvailable: model.extensions.isUpdateAvailable(for: listing.id),
            isShowingPermissions: isShowingPermissions,
            scheme: scheme,
            onPointerMove: { selectFromPointer(index) },
            onSelect: { model.selectResult(at: index) },
            onTogglePermissions: { model.togglePermissions(of: listing) },
            onInstall: {
                model.selectResult(at: index)
                model.installOrUpdate(listing)
            },
            onUninstall: { model.extensions.uninstall(listing.id) }
        )
        if isShowingPermissions {
            ExtensionPermissionsView(
                listing: listing,
                isInstallSelected: selectedButton == .install,
                applicationName: { model.applicationName(for: $0) },
                scheme: scheme,
                onInstall: { model.installOrUpdate(listing) }
            )
        }
    }

    private func selectFromPointer(_ index: Int) {
        let pointerLocation = NSEvent.mouseLocation
        guard pointerLocation != lastPointerLocation else { return }
        lastPointerLocation = pointerLocation
        // The rows still notice a pointer that moves over the options or the image in front of them.
        guard model.optionsMenu == nil, model.imagePreview == nil else { return }
        model.selectResult(at: index)
    }

    private func accessibilityIdentifier(for result: LauncherResult) -> String {
        switch result.target {
        case .clipboardEntry: return "clipboardEntry"
        case .savedCommand: return "savedCommandResult"
        default: break
        }
        return switch result.id {
        case LauncherResultID.settings: "openBeaconSettingsResult"
        case LauncherResultID.clipboardHistory: "clipboardHistoryResult"
        case LauncherResultID.terminal: "terminalResult"
        case LauncherResultID.newSavedCommand: "newCommandResult"
        case LauncherResultID.saveCommand: "saveCommandResult"
        case LauncherResultID.calculation: "calculationResult"
        case LauncherResultID.update: "updateResult"
        default: "launcherResult"
        }
    }
}
