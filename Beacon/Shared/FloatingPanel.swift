import AppKit

/// A borderless panel that floats over every app and takes the keyboard without activating Beacon, so the app
/// behind it gets the focus back as soon as the panel is gone.
///
/// The controller of the panel hides it once it is no longer the key window.
class FloatingPanel: NSPanel {
    init(contentRect: NSRect = .zero) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hasShadow = true
        animationBehavior = .utilityWindow
    }

    /// Borderless windows ignore the keyboard by default.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
