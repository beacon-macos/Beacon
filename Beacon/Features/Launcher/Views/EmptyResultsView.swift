import SwiftUI

struct EmptyResultsView: View {
    let model: LauncherModel
    let scheme: ColorScheme

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbolName)
                .font(.system(size: 18))
                .foregroundStyle(Color.beaconMuted(scheme))
                .symbolEffect(.rotate, isActive: isLoading)
            Text(title)
                .font(.beacon(13))
                .foregroundStyle(Color.beaconInk(scheme))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            help
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var help: some View {
        switch model.page {
        case .home:
            if model.query.isEmpty && !isLoading {
                Text("Search for an app or command, then press ⌘K to add it")
                    .font(.beacon(11.5))
                    .foregroundStyle(Color.beaconMuted(scheme))
            }
        case .extensions:
            if model.query.isEmpty, model.extensions.catalogState.errorMessage != nil {
                Button("Try Again", action: model.refreshExtensionCatalog)
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
            }
        case .clipboardHistory:
            if !model.clipboardHistory.isEnabled {
                Button("Turn On Clipboard History") {
                    model.clipboardHistory.isEnabled = true
                }
                .buttonStyle(BeaconButtonStyle(scheme: scheme))
                .accessibilityIdentifier("turnOnClipboardHistoryButton")
            }
        case .extensionCommand, .terminal, .newSavedCommand:
            EmptyView()
        }
    }

    private var isLoading: Bool {
        switch model.page {
        case .home: model.applications.isIndexing
        case .extensionCommand(let session): session.isLoading
        case .extensions: [.idle, .loading].contains(model.extensions.catalogState)
        // The clipboard page is empty for its own reasons, but the symbol still shows that apps are being indexed.
        case .clipboardHistory: model.applications.isIndexing
        case .terminal, .newSavedCommand: false
        }
    }

    private var symbolName: String {
        if isLoading { return "arrow.trianglehead.2.clockwise.rotate.90" }
        if model.commandSession?.errorMessage != nil { return "exclamationmark.triangle" }
        if model.commandSession?.isWaitingForReturn == true { return "return" }
        if !model.query.isEmpty { return "text.magnifyingglass" }
        return switch model.page {
        case .home: "star"
        case .extensionCommand: "tray"
        case .extensions:
            model.extensions.catalogState.errorMessage == nil ? "puzzlepiece.extension" : "exclamationmark.triangle"
        case .clipboardHistory: "doc.on.clipboard"
        case .terminal, .newSavedCommand: "terminal"
        }
    }

    private var title: String {
        switch model.page {
        case .home:
            isLoading ? "Indexing applications" : noResults(orWhenQueryIsEmpty: "No favorites yet")
        case .extensionCommand(let session):
            if session.isLoading {
                "Loading \(session.extensionName)"
            } else if session.isWaitingForReturn {
                "Press Return when the text is ready"
            } else {
                session.errorMessage ?? noResults(
                    orWhenQueryIsEmpty: emptyCommandTitle(isLive: session.isLive)
                )
            }
        case .extensions:
            isLoading ? "Loading extensions" : noResults(orWhenQueryIsEmpty: emptyCatalogTitle)
        case .clipboardHistory:
            model.clipboardHistory.isEnabled
                ? noResults(orWhenQueryIsEmpty: "Text and images you copy appear here")
                : "Clipboard history is off"
        // Never empty, because it shows the terminal instead of results.
        case .terminal:
            ""
        case .newSavedCommand:
            "Type a command to run it from the launcher later"
        }
    }

    private func emptyCommandTitle(isLive: Bool) -> String {
        guard isLive else { return "Nothing to show" }
        return model.runsCommandOnReturn ? "Type a text, then press Return" : "Results appear here as you type"
    }

    private var emptyCatalogTitle: String {
        model.extensions.catalogState.errorMessage ?? "No extensions are available yet"
    }

    private func noResults(orWhenQueryIsEmpty emptyQueryTitle: String) -> String {
        model.query.isEmpty ? emptyQueryTitle : "No results for “\(model.query)”"
    }
}
