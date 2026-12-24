import AppKit
import SwiftUI

/// Applies the chosen theme to the window, so AppKit views such as the shortcut recorder follow it.
struct WindowAppearance: NSViewRepresentable {
    let appearance: NSAppearance?

    func makeNSView(context: Context) -> WindowAppearanceView {
        WindowAppearanceView()
    }

    func updateNSView(_ view: WindowAppearanceView, context: Context) {
        view.windowAppearance = appearance
    }
}

final class WindowAppearanceView: NSView {
    var windowAppearance: NSAppearance? {
        didSet { window?.appearance = windowAppearance }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.appearance = windowAppearance
    }
}
