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
                        row(for: result, at: index)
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
        }
        .onChange(of: model.query, initial: true) { _, _ in
            lastPointerLocation = NSEvent.mouseLocation
        }
    }

    @ViewBuilder
    private func row(for result: LauncherResult, at index: Int) -> some View {
        let isSelected = !model.isSettingsButtonSelected && index == model.selectedIndex
        if case .extensionListing(let listing) = result.target {
            ExtensionListingRow(
                listing: listing,
                icon: result.icon,
                symbolName: result.symbolName,
                isSelected: isSelected,
                isBusy: model.extensions.busyExtensionIDs.contains(listing.id),
                isUpdateAvailable: model.extensions.isUpdateAvailable(for: listing.id),
                scheme: scheme,
                onPointerMove: { selectFromPointer(index) },
                onSelect: { model.selectResult(at: index) },
                onInstall: { Task { await model.extensions.install(listing.id) } },
                onUninstall: { model.extensions.uninstall(listing.id) }
            )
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

    private func selectFromPointer(_ index: Int) {
        let pointerLocation = NSEvent.mouseLocation
        guard pointerLocation != lastPointerLocation else { return }
        lastPointerLocation = pointerLocation
        model.selectResult(at: index)
    }

    private func accessibilityIdentifier(for result: LauncherResult) -> String {
        if case .clipboardEntry = result.target { return "clipboardEntry" }
        return switch result.id {
        case LauncherResultID.settings: "openBeaconSettingsResult"
        case LauncherResultID.clipboardHistory: "clipboardHistoryResult"
        case LauncherResultID.calculation: "calculationResult"
        case LauncherResultID.update: "updateResult"
        default: "launcherResult"
        }
    }
}
