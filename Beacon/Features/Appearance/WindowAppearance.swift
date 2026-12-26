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

extension View {
    func windowStyle(_ appearance: AppearanceSettings) -> some View {
        background(Color.beaconCanvas(appearance.colorScheme))
            .overlay {
                Rectangle()
                    .strokeBorder(Color.beaconBorder(appearance.colorScheme))
                    .allowsHitTesting(false)
            }
            .background(WindowAppearance(appearance: appearance.theme.appearance))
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
