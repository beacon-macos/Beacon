import AppKit
import SwiftUI

/// Puts together the settings sections, which live with the features they belong to.
struct SettingsView: View {
    let appearance: AppearanceSettings
    let shortcuts: ShortcutSettings
    let clipboardHistory: ClipboardHistory
    let updater: Updater
    let onManageExtensions: () -> Void
    let onInstallUpdate: () -> Void
    let onClose: () -> Void

    private var scheme: ColorScheme {
        appearance.colorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsTitleBar(scheme: scheme, onClose: onClose)
            BeaconRule(scheme: scheme)
            ScrollView {
                sections
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: 640)
        .frame(maxHeight: maximumHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.beaconCanvas(scheme))
        .overlay {
            Rectangle()
                .strokeBorder(Color.beaconBorder(scheme))
                .allowsHitTesting(false)
        }
        .background(WindowAppearance(appearance: appearance.theme.appearance))
        .animation(.easeInOut(duration: 0.25), value: scheme)
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 20) {
            GeneralSettingsSection(appearance: appearance, shortcuts: shortcuts)
            ExtensionSettingsSection(scheme: scheme, onManageExtensions: onManageExtensions)
            ClipboardSettingsSection(history: clipboardHistory, scheme: scheme)
            UpdateSettingsSection(updater: updater, scheme: scheme, onInstallUpdate: onInstallUpdate)
            KeyboardSettingsSection(scheme: scheme)
        }
        .padding(24)
        .accessibilityIdentifier("settingsView")
    }

    /// Leaves a margin so the window never extends past the screen.
    private var maximumHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) - 80
    }
}

#Preview {
    SettingsView(dependencies: .preview) {}
}
