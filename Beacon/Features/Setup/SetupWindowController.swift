import AppKit
import SwiftUI

@MainActor
final class SetupWindowController: NSWindowController {
    init(model: SetupModel, appearance: AppearanceSettings) {
        let window = SetupWindow(
            contentRect: .zero,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to Beacon"
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.backgroundColor = BeaconColor.canvas.dynamicNSColor
        window.onKeyDown = model.handleKeyDown

        super.init(window: window)
        let content = NSHostingController(rootView: SetupView(model: model, appearance: appearance))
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

/// Borderless windows ignore the keyboard by default.
private final class SetupWindow: NSWindow {
    /// Returns whether it handled the key.
    var onKeyDown: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        onKeyDown?(event) == true || super.performKeyEquivalent(with: event)
    }

    /// Handles the keys here, because they must work whichever view has the focus.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKeyDown?(event) == true { return }
        super.sendEvent(event)
    }
}
