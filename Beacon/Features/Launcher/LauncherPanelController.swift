import AppKit
import SwiftUI

extension Notification.Name {
    static let beaconDidShow = Notification.Name("Beacon.didShow")
}

@MainActor
final class LauncherPanelController: NSWindowController, NSWindowDelegate {
    private let model: LauncherModel
    private let appearance: AppearanceSettings

    var onHide: (() -> Void)?

    init(model: LauncherModel, appearance: AppearanceSettings) {
        self.model = model
        self.appearance = appearance

        let panel = FloatingPanel(contentRect: NSRect(origin: .zero, size: LauncherView.size))
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.contentView = NSHostingView(rootView: LauncherView(model: model, appearance: appearance))
        panel.setFrameAutosaveName("BeaconLauncherPanel")

        super.init(window: panel)
        panel.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func toggle() {
        if window?.isVisible == true {
            hide()
        } else {
            show()
        }
    }

    func show() {
        guard let panel = window else { return }
        model.prepareForPresentation()
        panel.appearance = appearance.theme.appearance

        if !panel.isVisible {
            panel.center()
        }
        panel.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: .beaconDidShow, object: nil)
    }

    func hide() {
        window?.orderOut(nil)
        model.closeImagePreview()
        onHide?()
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }
}
