import AppKit
import SwiftUI

/// Shows the settings in a borderless window, because the system title bar would draw over their own one.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let model: SettingsModel

    init(makeContent: (_ onClose: @escaping () -> Void) -> SettingsView) {
        let window = SettingsWindow(
            contentRect: .zero,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Beacon Settings"
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.backgroundColor = BeaconColor.canvas.dynamicNSColor

        let view = makeContent { [weak window] in window?.close() }
        model = view.model
        window.onKeyDown = view.model.handleKeyDown
        window.onEscape = view.model.goBack

        super.init(window: window)
        let content = NSHostingController(rootView: view)
        content.sizingOptions = .preferredContentSize
        window.contentViewController = content
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(settingsOfExtension extensionID: String? = nil) {
        guard let window else { return }
        if !window.isVisible {
            model.open(model.tab)
            window.layoutIfNeeded()
            window.center()
        }
        if let extensionID {
            model.openSettings(ofExtension: extensionID)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// Borderless windows ignore the keyboard and ⌘W by default.
private final class SettingsWindow: NSWindow {
    var onKeyDown: ((NSEvent, _ isEditingText: Bool) -> Bool)?
    /// Returns `false` to close the window.
    var onEscape: (() -> Bool)?

    private var isEditingText: Bool {
        firstResponder is NSTextView
    }

    private var isRecordingShortcut: Bool {
        (firstResponder as? ShortcutRecorderView)?.isRecording == true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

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
