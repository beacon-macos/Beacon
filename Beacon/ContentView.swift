//
//  ContentView.swift
//  Beacon
//
//  Created by Denys Yazan on 22.08.2026.
//

import AppKit
import SwiftUI

struct ContentView: View {
    @Environment(\.openSettings) private var openSettings
    @Bindable var model: LauncherModel
    @FocusState private var searchFocused: Bool
    @State private var lastPointerLocation: NSPoint?

    private var scheme: ColorScheme {
        model.resolvedColorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            BeaconRule(scheme: scheme)
            if model.isShowingExtensions {
                extensionsNotice
                BeaconRule(scheme: scheme)
            }
            results
            BeaconRule(scheme: scheme)
            footer
        }
        .frame(width: 720, height: 500)
        .background(Color.beaconCanvas(scheme))
        .overlay {
            Rectangle()
                .strokeBorder(Color.beaconBorder(scheme))
                .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.25), value: scheme)
        .task {
            model.onOpenSettings = {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
            await focusSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: .beaconDidShow)) { _ in
            Task { await focusSearch() }
        }
        .onExitCommand {
            model.goBack()
        }
        .onKeyPress(.delete, phases: [.down, .repeat]) { keyPress in
            if keyPress.modifiers.contains(.command), model.isShowingExtensions || model.isShowingClipboardHistory {
                if keyPress.phase == .down {
                    if model.isShowingExtensions {
                        model.uninstallSelectedExtension()
                    } else {
                        model.removeSelectedClipboardEntry()
                    }
                }
                return .handled
            }
            guard model.isShowingPage, model.query.isEmpty else { return .ignored }
            model.goBack()
            return .handled
        }
        .onKeyPress(.upArrow, phases: [.down, .repeat]) { keyPress in
            if keyPress.modifiers.contains(.option), model.canReorderFavoriteForSelection {
                model.moveFavoriteForSelection(by: -1)
                return .handled
            }
            model.moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow, phases: [.down, .repeat]) { keyPress in
            if keyPress.modifiers.contains(.option), model.canReorderFavoriteForSelection {
                model.moveFavoriteForSelection(by: 1)
                return .handled
            }
            model.moveSelection(by: 1)
            return .handled
        }
        .onKeyPress(.return) {
            guard model.isSettingsButtonSelected || LauncherModel.normalized(model.query).isEmpty else {
                return .ignored
            }
            model.runSelected()
            return .handled
        }
        .onKeyPress("k", phases: .down) { keyPress in
            guard keyPress.modifiers.contains(.command) else { return .ignored }
            return model.toggleFavoriteForSelection() ? .handled : .ignored
        }
        .onChange(of: model.query) { _, _ in
            lastPointerLocation = NSEvent.mouseLocation
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .frame(width: 20)
                .accessibilityHidden(true)

            if let session = model.commandSession {
                pageChip(
                    title: session.title,
                    icon: session.icon,
                    symbolName: session.symbolName,
                    accessibilityLabel: "\(session.title), \(session.extensionName). Back to all results",
                    identifier: "extensionCommandChip"
                )
            } else if model.isShowingExtensions {
                pageChip(
                    title: "Extensions",
                    icon: nil,
                    symbolName: "puzzlepiece.extension.fill",
                    accessibilityLabel: "Extensions. Back to all results",
                    identifier: "extensionsPageChip"
                )
            } else if model.isShowingClipboardHistory {
                pageChip(
                    title: "Clipboard History",
                    icon: nil,
                    symbolName: "doc.on.clipboard.fill",
                    accessibilityLabel: "Clipboard History. Back to all results",
                    identifier: "clipboardHistoryChip"
                )
            }

            TextField(searchPlaceholder, text: $model.query)
                .textFieldStyle(.plain)
                .font(.beacon(16))
                .foregroundStyle(Color.beaconInk(scheme))
                .tint(Color.beaconAccent(scheme))
                .focused($searchFocused)
                .onSubmit { runCurrentSelection() }
                .accessibilityIdentifier("launcherSearchField")
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
    }

    private var searchPlaceholder: String {
        if let session = model.commandSession { return session.placeholder }
        if model.isShowingClipboardHistory { return "Search clipboard history" }
        return model.isShowingExtensions ? "Search extensions" : "Search apps and commands"
    }

    private func pageChip(
        title: String,
        icon: NSImage?,
        symbolName: String,
        accessibilityLabel: String,
        identifier: String
    ) -> some View {
        Button {
            model.goBack()
        } label: {
            HStack(spacing: 6) {
                if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: symbolName)
                        .font(.system(size: 11))
                }
                Text(title)
                    .font(.beacon(12, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.beaconAccent(scheme))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(Color.beaconSelection(scheme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("Back to all results")
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    private var extensionsNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("Extensions come from")
                Link(
                    ExtensionManager.repositoryName,
                    destination: URL(string: "https://github.com/\(ExtensionManager.repositoryName)")!
                )
                Text("and can read your files. Install only extensions you trust.")
            }
            .font(.beacon(10.5))
            .foregroundStyle(Color.beaconMuted(scheme))
            .tint(Color.beaconAccent(scheme))

            if let errorMessage = extensionsErrorMessage {
                HStack(spacing: 12) {
                    BeaconErrorMessage(message: errorMessage, scheme: scheme)
                    if model.extensions.errorMessage == nil {
                        Button("Try Again") {
                            model.refreshExtensionCatalog()
                        }
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extensionsNotice")
    }

    private var extensionsErrorMessage: String? {
        if let errorMessage = model.extensions.errorMessage { return errorMessage }
        guard case .failed(let message) = model.extensions.catalogState, !model.results.isEmpty else { return nil }
        return "Couldn’t load the extension catalog. \(message)"
    }

    @ViewBuilder
    private var results: some View {
        if model.results.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: emptyStateSymbol)
                    .font(.system(size: 18))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .symbolEffect(.rotate, isActive: isLoadingResults)
                Text(emptyStateTitle)
                    .font(.beacon(13))
                    .foregroundStyle(Color.beaconInk(scheme))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                if model.query.isEmpty && !model.isIndexing && !model.isShowingPage {
                    Text("Search for an app or command, then press ⌘K")
                        .font(.beacon(11.5))
                        .foregroundStyle(Color.beaconMuted(scheme))
                }
                if model.isShowingExtensions, model.query.isEmpty, isExtensionCatalogFailed {
                    Button("Try Again") {
                        model.refreshExtensionCatalog()
                    }
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                }
                if model.isShowingClipboardHistory, !model.clipboardHistory.isEnabled {
                    Button("Turn On Clipboard History") {
                        model.clipboardHistory.isEnabled = true
                    }
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    .accessibilityIdentifier("turnOnClipboardHistoryButton")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
                            resultRow(result, at: index)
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
        }
    }

    @ViewBuilder
    private func resultRow(_ result: LauncherResult, at index: Int) -> some View {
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
                onPointerMove: { updateSelectionFromPointer(to: index) },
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
                onPointerMove: { updateSelectionFromPointer(to: index) },
                onRun: {
                    model.selectResult(at: index)
                    model.runSelected()
                }
            )
            .accessibilityIdentifier(resultIdentifier(for: result))
        }
    }

    private var footer: some View {
        HStack(spacing: 18) {
            if model.isShowingExtensions {
                if let listing = model.selectedExtensionListing {
                    if let title = installActionTitle(for: listing) {
                        KeyHint("↵", title.lowercased(), scheme: scheme)
                    }
                    KeyHint("↑↓", "navigate", scheme: scheme)
                    if listing.isInstalled {
                        KeyHint("⌘⌫", "uninstall", scheme: scheme)
                    }
                } else {
                    KeyHint("↑↓", "navigate", scheme: scheme)
                }
                KeyHint("esc", "back", scheme: scheme)
            } else if model.isShowingClipboardHistory {
                if !model.results.isEmpty {
                    KeyHint("↵", returnActionTitle.lowercased(), scheme: scheme)
                    KeyHint("↑↓", "navigate", scheme: scheme)
                    KeyHint("⌘⌫", "delete", scheme: scheme)
                }
                KeyHint("esc", "back", scheme: scheme)
            } else {
                KeyHint("↵", returnActionTitle.lowercased(), scheme: scheme)
                KeyHint("↑↓", "navigate", scheme: scheme)
                if model.commandSession == nil {
                    KeyHint("⌘K", "favorite", scheme: scheme)
                    KeyHint("⌥↑↓", "reorder", scheme: scheme)
                } else {
                    KeyHint("esc", "back", scheme: scheme)
                }
            }
            Spacer()
            Button {
                model.openSettings()
            } label: {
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
        .font(.beacon(11))
        .padding(.leading, 14)
        .frame(height: 30)
    }

    private func resultIdentifier(for result: LauncherResult) -> String {
        if case .clipboardEntry = result.target { return "clipboardEntry" }
        switch result.id {
        case LauncherModel.settingsResultID: return "openBeaconSettingsResult"
        case LauncherModel.clipboardHistoryResultID: return "clipboardHistoryResult"
        case LauncherModel.calculationResultID: return "calculationResult"
        case LauncherModel.updateResultID: return "updateResult"
        default: return "launcherResult"
        }
    }

    private var returnActionTitle: String {
        guard !model.isSettingsButtonSelected, model.results.indices.contains(model.selectedIndex) else { return "Open" }
        switch model.results[model.selectedIndex].target {
        case .copy, .clipboardEntry: return "Copy"
        case .reloadExchangeRates: return "Try Again"
        case .checkForUpdates: return "Check"
        case .update: return model.updater.canInstallUpdate ? "Update" : "Download"
        default: return "Open"
        }
    }

    private func focusSearch() async {
        try? await Task.sleep(for: .milliseconds(80))
        searchFocused = true
    }

    private func runCurrentSelection() {
        model.runSelected()
    }

    private func updateSelectionFromPointer(to index: Int) {
        let pointerLocation = NSEvent.mouseLocation
        guard pointerLocation != lastPointerLocation else { return }
        lastPointerLocation = pointerLocation
        model.selectResult(at: index)
    }

    private func installActionTitle(for listing: ExtensionManager.Listing) -> String? {
        if !listing.isInstalled { return "Install" }
        return model.extensions.isUpdateAvailable(for: listing.id) ? "Update" : nil
    }

    private var isExtensionCatalogFailed: Bool {
        if case .failed = model.extensions.catalogState { return true }
        return false
    }

    private var isLoadingResults: Bool {
        if let session = model.commandSession { return session.isLoading }
        if model.isShowingExtensions {
            return [.idle, .loading].contains(model.extensions.catalogState)
        }
        return model.isIndexing
    }

    private var emptyStateSymbol: String {
        if isLoadingResults { return "arrow.trianglehead.2.clockwise.rotate.90" }
        if model.commandSession?.errorMessage != nil { return "exclamationmark.triangle" }
        if !model.query.isEmpty { return "text.magnifyingglass" }
        if model.isShowingExtensions {
            return isExtensionCatalogFailed ? "exclamationmark.triangle" : "puzzlepiece.extension"
        }
        if model.isShowingClipboardHistory { return "doc.on.clipboard" }
        return model.commandSession == nil ? "star" : "tray"
    }

    private var emptyStateTitle: String {
        if model.isShowingExtensions {
            if isLoadingResults { return "Loading extensions" }
            if !model.query.isEmpty { return "No results for “\(model.query)”" }
            if case .failed(let message) = model.extensions.catalogState {
                return "Couldn’t load the extension catalog. \(message)"
            }
            return "No extensions are available yet"
        }
        if model.isShowingClipboardHistory {
            if !model.clipboardHistory.isEnabled { return "Clipboard history is off" }
            return model.query.isEmpty ? "Text you copy appears here" : "No results for “\(model.query)”"
        }
        if let session = model.commandSession {
            if session.isLoading { return "Loading \(session.extensionName)" }
            if let errorMessage = session.errorMessage { return errorMessage }
            return model.query.isEmpty ? "Nothing to show" : "No results for “\(model.query)”"
        }
        if model.isIndexing { return "Indexing applications" }
        return model.query.isEmpty ? "No favorites yet" : "No results for “\(model.query)”"
    }
}

private struct ResultRow: View {
    let result: LauncherResult
    let isSelected: Bool
    let isFavorite: Bool
    let scheme: ColorScheme
    let onPointerMove: () -> Void
    let onRun: () -> Void

    var body: some View {
        Button(action: onRun) {
            HStack(spacing: 10) {
                ResultIcon(icon: result.icon, symbolName: result.symbolName, tint: result.tint, scheme: scheme)

                RowText(title: result.title, detail: result.subtitle, scheme: scheme)

                Spacer(minLength: 12)

                if result.isExtensionCommand {
                    BeaconTag(title: "extension", scheme: scheme)
                }

                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.beaconMuted(scheme))
                        .accessibilityLabel("Favorite")
                }

                if isSelected {
                    Text("↵")
                        .font(.beacon(12, weight: .semibold))
                        .foregroundStyle(Color.beaconAccent(scheme))
                }
            }
            .modifier(RowChrome(isSelected: isSelected, scheme: scheme))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onContinuousHover { phase in
            if case .active = phase {
                onPointerMove()
            }
        }
    }
}

private struct ExtensionListingRow: View {
    let listing: ExtensionManager.Listing
    let icon: NSImage?
    let symbolName: String
    let isSelected: Bool
    let isBusy: Bool
    let isUpdateAvailable: Bool
    let scheme: ColorScheme
    let onPointerMove: () -> Void
    let onSelect: () -> Void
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
                if isUpdateAvailable {
                    Button("Update", action: onInstall)
                        .accessibilityIdentifier("updateExtensionButton")
                }
                if listing.isInstalled {
                    Button("Uninstall", action: onUninstall)
                        .accessibilityIdentifier("uninstallExtensionButton")
                } else {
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
}

/// A single line with the title first and the detail in the space that is left.
private struct RowText: View {
    let title: String
    var note: String?
    let detail: String
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.beacon(13, weight: .medium))
                .foregroundStyle(Color.beaconInk(scheme))
                .layoutPriority(1)
            if let note {
                Text(note)
                    .font(.beacon(11))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .fixedSize()
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(.beacon(11.5))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .frame(minWidth: 140, alignment: .leading)
                    .help(detail)
            }
        }
        .lineLimit(1)
    }
}

/// Full-width row with an accent bar on its leading edge while it is selected.
private struct RowChrome: ViewModifier {
    let isSelected: Bool
    let scheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .frame(height: 34)
            .contentShape(Rectangle())
            .background(isSelected ? Color.beaconSelection(scheme) : .clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle()
                        .fill(Color.beaconAccent(scheme))
                        .frame(width: 2)
                }
            }
    }
}

private struct ResultIcon: View {
    let icon: NSImage?
    let symbolName: String
    let tint: BeaconTint
    let scheme: ColorScheme

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: symbolName)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.beaconTint(tint, scheme))
            }
        }
        .frame(width: 20, height: 20)
    }
}

#Preview {
    ContentView(model: LauncherModel.preview)
}
