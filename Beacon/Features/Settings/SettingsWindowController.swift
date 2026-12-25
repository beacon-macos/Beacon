import AppKit
import SwiftUI

/// Shows the settings in a panel that closes when it loses the focus, like the launcher.
///
/// The panel and its content stay in memory, so the settings open again as they were left.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let model: SettingsModel

    var onHide: (() -> Void)?

    init(makeContent: (_ onClose: @escaping () -> Void) -> SettingsView) {
        let window = SettingsPanel()
        window.title = "Beacon Settings"
        window.backgroundColor = BeaconColor.canvas.dynamicNSColor

        let view = makeContent { [weak window] in window?.close() }
        model = view.model
        window.onKeyDown = view.model.handleKeyDown
        window.onEscape = view.model.goBack

        super.init(window: window)
        let content = NSHostingController(rootView: view)
        content.sizingOptions = .preferredContentSize
        window.contentViewController = content
        window.delegate = self
        window.onClose = { [weak self] in self?.onHide?() }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(settingsOfExtension extensionID: String? = nil) {
        guard let window else { return }
        if !window.isVisible {
            window.layoutIfNeeded()
            window.center()
        }
        // Opening the same page again would clear what the person typed there.
        if let extensionID, model.openExtension?.id != extensionID {
            model.openSettings(ofExtension: extensionID)
        }
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        window?.close()
    }
}

/// Borderless windows ignore ⌘W by default.
private final class SettingsPanel: FloatingPanel {
    var onKeyDown: ((NSEvent, _ isEditingText: Bool) -> Bool)?
    /// Returns `false` to close the window.
    var onEscape: (() -> Bool)?
    var onClose: (() -> Void)?

    private var isEditingText: Bool {
        firstResponder is NSTextView
    }

    private var isRecordingShortcut: Bool {
        (firstResponder as? ShortcutRecorderView)?.isRecording == true
    }

    /// Stops recording, so that the settings do not open again waiting for a shortcut.
    override func close() {
        if isRecordingShortcut {
            makeFirstResponder(nil)
        }
        super.close()
        onClose?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command, event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        // macOS offers key combinations here first and may not send them on as key presses.
        if !isRecordingShortcut, onKeyDown?(event, isEditingText) == true {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Handles the keys here, because they must work whichever view has the focus, and SwiftUI does not pass
    /// Escape on to the window. The shortcut recorder gets every key while it records.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown, !isRecordingShortcut else {
            super.sendEvent(event)
            return
        }
        if event.keyCode == 53 {
            if onEscape?() != true { close() }
        } else if onKeyDown?(event, isEditingText) != true {
            super.sendEvent(event)
        }
    }
}
