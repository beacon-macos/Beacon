import AppKit
import SwiftUI

struct LauncherView: View {
    static let size = CGSize(width: 720, height: 500)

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
            notices
            results
            if let errorMessage = model.errorMessage {
                BeaconErrorMessage(message: errorMessage, scheme: scheme)
                    .padding(10)
                    .accessibilityIdentifier("launcherError")
            }
            BeaconRule(scheme: scheme)
            LauncherFooter(model: model, scheme: scheme)
        }
        .frame(width: Self.size.width, height: Self.size.height)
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
        .onChange(of: model.query) { model.openTerminalIfRequested() }
        .onChange(of: model.isShowingTerminal) { Task { await focusSearch() } }
        .onChange(of: model.isEditingLongText) { Task { await focusSearch() } }
        .modifier(LauncherKeyCommands(model: model))
    }

    @ViewBuilder
    private var notices: some View {
        if model.isShowingUpdateNotice {
            UpdateNotice(
                version: model.updater.currentVersion,
                scheme: scheme,
                onOpenChangelog: model.openChangelog
            )
            BeaconRule(scheme: scheme)
        }
        if model.isShowingExtensions {
            ExtensionsNotice(
                extensions: model.extensions,
                showsCatalogError: !model.results.isEmpty,
                scheme: scheme,
                onRetry: model.refreshExtensionCatalog
            )
            BeaconRule(scheme: scheme)
        }
    }

    private var results: some View {
        Group {
            if let session = model.terminalSession {
                TerminalView(session: session, model: model)
            } else if model.results.isEmpty {
                EmptyResultsView(model: model, scheme: scheme)
            } else {
                ResultsList(model: model, scheme: scheme)
                    .accessibilityHidden(model.imagePreview != nil)
                    .overlay {
                        if let preview = model.imagePreview {
                            ClipboardImagePreviewView(preview: preview, scheme: scheme)
                        }
                    }
            }
        }
        .overlay {
            if let menu = model.optionsMenu {
                ResultOptionsView(
                    menu: menu,
                    scheme: scheme,
                    onSelect: model.selectOption,
                    onChoose: { index in
                        model.selectOption(at: index)
                        model.chooseSelectedOption()
                    },
                    onClose: model.closeOptions
                )
            }
        }
    }

    /// The panel accepts focus only shortly after it appears. The terminal page has no search field.
    private func focusSearch() async {
        // Without a change, SwiftUI does not focus the field again after the panel was closed.
        isSearchFocused = false
        try? await Task.sleep(for: .milliseconds(80))
        guard !model.isShowingTerminal else { return }
        isSearchFocused = true

        if model.isEditingLongText {
            await moveInsertionPointToEnd()
        }
    }

    /// Focusing the field selects the text, which the next key would replace.
    private func moveInsertionPointToEnd() async {
        for _ in 0..<10 {
            try? await Task.sleep(for: .milliseconds(10))
            guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { continue }
            editor.moveToEndOfDocument(nil)
            return
        }
    }
}

#Preview {
    let dependencies = AppDependencies.preview
    LauncherView(model: dependencies.launcher, appearance: dependencies.appearance)
}
