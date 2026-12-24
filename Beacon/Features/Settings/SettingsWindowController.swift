import AppKit
import SwiftUI

/// Shows the settings in a borderless window, because the system title bar would draw over their own one.
@MainActor
final class SettingsWindowController: NSWindowController {
    /// `makeContent` receives the action that closes the window.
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

        super.init(window: window)
        let content = NSHostingController(rootView: makeContent { [weak window] in
            window?.close()
        })
        content.sizingOptions = .preferredContentSize
        window.contentViewController = content
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard let window else { return }
        if !window.isVisible {
            window.layoutIfNeeded()
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// Borderless windows ignore the keyboard and ⌘W by default.
private final class SettingsWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command, event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// SwiftUI does not pass Escape on to the window. The shortcut recorder keeps it to cancel recording.
    override func sendEvent(_ event: NSEvent) {
        let isRecordingShortcut = (firstResponder as? ShortcutRecorderView)?.isRecording == true
        if event.type == .keyDown, event.keyCode == 53, !isRecordingShortcut {
            close()
        } else {
            super.sendEvent(event)
        }
    }
}
