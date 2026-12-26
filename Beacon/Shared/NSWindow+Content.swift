import AppKit
import SwiftUI

extension NSWindow {
    func setContent(_ view: some View) {
        let content = NSHostingController(rootView: view)
        content.sizingOptions = .preferredContentSize
        contentViewController = content
    }

    func centerIfHidden() {
        guard !isVisible else { return }
        layoutIfNeeded()
        center()
    }
}
