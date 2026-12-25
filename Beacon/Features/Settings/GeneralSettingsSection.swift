import SwiftUI

struct GeneralSettingsSection: View {
    let model: SettingsModel

    private var scheme: ColorScheme {
        model.scheme
    }

    private var shortcuts: ShortcutSettings {
        model.shortcuts
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(
                title: "Appearance",
                detail: "Choose how Beacon looks, or follow the system setting.",
                scheme: scheme
            ) {
                BeaconPicker(
                    title: "Theme",
                    options: AppTheme.allCases,
                    selection: Binding { model.appearance.theme } set: { model.select($0) },
                    scheme: scheme,
                    name: \.displayName
                )
                    .accessibilityIdentifier("themePicker")
                    .settingsControl(.theme, in: model)
            }

            BeaconRule(scheme: scheme)

            SettingsRow(
                title: "Open shortcut",
                detail: "Show or hide Beacon from anywhere in macOS. Click the field or press Return on it, then press a key combination or double-tap a modifier.",
                scheme: scheme
            ) {
                VStack(alignment: .trailing, spacing: 8) {
                    ShortcutRecorder(
                        shortcut: shortcuts.shortcut,
                        isRecording: model.isRecordingShortcut,
                        onRecordingChange: model.shortcutRecordingChanged
                    ) { shortcuts.shortcut = $0 }
                        .frame(width: 190, height: 28)
                        .accessibilityIdentifier("shortcutRecorder")
                        .settingsControl(.shortcut, in: model)

                    Button("Reset to default") { model.activate(.resetShortcut) }
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                        .settingsControl(.resetShortcut, in: model)
                }
            }

            if let error = shortcuts.registrationError {
                BeaconErrorMessage(message: error, scheme: scheme)
                    .padding(.bottom, 14)
            }

            BeaconRule(scheme: scheme)

            SettingsRow(
                title: "Open at login",
                detail: model.loginItem.errorMessage
                    ?? "Start Beacon in the menu bar when you log in to your Mac, so its shortcut always works.",
                scheme: scheme
            ) {
                Toggle(
                    "Open at login",
                    isOn: Binding { model.loginItem.isEnabled } set: { model.loginItem.setEnabled($0) }
                )
                    .labelsHidden()
                    .toggleStyle(BeaconToggleStyle(scheme: scheme))
                    .accessibilityIdentifier("openAtLoginToggle")
                    .settingsControl(.openAtLogin, in: model)
            }
        }
    }
}
