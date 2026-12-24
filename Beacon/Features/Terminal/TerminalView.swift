import AppKit
import SwiftUI

/// What commands printed, with the newest at the bottom, or the screen of a program that takes over the terminal.
struct TerminalView: View {
    let model: LauncherModel
    let scheme: ColorScheme

    private var session: TerminalSession {
        model.terminal
    }

    var body: some View {
        if let screen = session.interactiveScreen {
            TerminalScreenView(screen: screen, onInput: session.send, onLauncherKey: performLauncherKey)
        } else if session.entries.isEmpty {
            emptyState
        } else {
            TerminalTranscript(entries: session.entries)
        }
    }

    /// The program gets every key except ⌘K and the ones that move through the options which ⌘K shows.
    private func performLauncherKey(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            guard event.characters == "k" else { return false }
            model.toggleOptions()
            return true
        }
        guard model.optionsMenu != nil else { return false }
        switch event.specialKey {
        case .upArrow: model.moveSelection(by: -1)
        case .downArrow: model.moveSelection(by: 1)
        case .carriageReturn, .enter: if !event.isARepeat { model.runSelected() }
        default: if event.characters == "\u{1B}" { model.closeOptions() }
        }
        return true
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "terminal")
                .font(.system(size: 18))
                .foregroundStyle(Color.beaconMuted(scheme))
            Text("Type a command and press Return")
                .font(.beacon(13))
                .foregroundStyle(Color.beaconInk(scheme))
            Text("Programs such as vim open right here")
                .font(.beacon(11.5))
                .foregroundStyle(Color.beaconMuted(scheme))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
