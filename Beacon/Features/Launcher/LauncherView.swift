import AppKit
import SwiftUI

struct LauncherView: View {
    @Bindable var model: LauncherModel
    let appearance: AppearanceSettings
    @FocusState private var isSearchFocused: Bool

    private var scheme: ColorScheme {
        appearance.colorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            LauncherSearchBar(model: model, isFocused: $isSearchFocused, scheme: scheme)
            BeaconRule(scheme: scheme)
            if model.isShowingExtensions {
                ExtensionsNotice(
                    extensions: model.extensions,
                    selectedListing: model.selectedExtensionListing,
                    showsCatalogError: !model.results.isEmpty,
                    scheme: scheme,
                    onRetry: model.refreshExtensionCatalog
                )
                BeaconRule(scheme: scheme)
            }
            if model.results.isEmpty {
                EmptyResultsView(model: model, scheme: scheme)
            } else {
                ResultsList(model: model, scheme: scheme)
            }
            BeaconRule(scheme: scheme)
            LauncherFooter(model: model, scheme: scheme)
        }
        .frame(width: 720, height: 500)
        .background(Color.beaconCanvas(scheme))
        .overlay {
            Rectangle()
                .strokeBorder(Color.beaconBorder(scheme))
                .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.25), value: scheme)
        .task { await focusSearch() }
        .onReceive(NotificationCenter.default.publisher(for: .beaconDidShow)) { _ in
            Task { await focusSearch() }
        }
        .modifier(LauncherKeyCommands(model: model))
    }

    /// The panel accepts focus only shortly after it appears.
    private func focusSearch() async {
        try? await Task.sleep(for: .milliseconds(80))
        isSearchFocused = true
    }
}

#Preview {
    let dependencies = AppDependencies.preview
    LauncherView(model: dependencies.launcher, appearance: dependencies.appearance)
}
