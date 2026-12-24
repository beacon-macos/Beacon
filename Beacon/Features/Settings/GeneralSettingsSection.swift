import SwiftUI

struct GeneralSettingsSection: View {
    let appearance: AppearanceSettings
    let shortcuts: ShortcutSettings

    private var scheme: ColorScheme {
        appearance.colorScheme
    }

    var body: some View {
        SettingsSection(title: "General", scheme: scheme) {
            SettingsRow(
                title: "Appearance",
                detail: "Choose how Beacon looks, or follow the system setting.",
                scheme: scheme
            ) {
                ThemePicker(theme: animatedTheme, scheme: scheme)
                    .accessibilityIdentifier("themePicker")
            }

            BeaconRule(scheme: scheme)

            SettingsRow(
                title: "Open shortcut",
                detail: "Show or hide Beacon from anywhere in macOS. Click the field, then press a key combination or double-tap a modifier.",
                scheme: scheme
            ) {
                VStack(alignment: .trailing, spacing: 6) {
                    ShortcutRecorder(shortcut: shortcuts.shortcut) { shortcuts.shortcut = $0 }
                        .frame(width: 190, height: 28)
                        .accessibilityIdentifier("shortcutRecorder")

                    Button("Reset to default") { shortcuts.shortcut = .default }
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                        .disabled(shortcuts.shortcut == .default)
                }
            }

            if let error = shortcuts.registrationError {
                BeaconErrorMessage(message: error, scheme: scheme)
                    .padding(.bottom, 14)
            }
        }
    }

    private var animatedTheme: Binding<AppTheme> {
        Binding {
            appearance.theme
        } set: { theme in
            withAnimation(.easeInOut(duration: 0.25)) {
                appearance.theme = theme
            }
        }
    }
}
