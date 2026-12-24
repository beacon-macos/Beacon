import SwiftUI

struct ClipboardSettingsSection: View {
    @Bindable var history: ClipboardHistory
    let scheme: ColorScheme

    var body: some View {
        SettingsSection(title: "Clipboard", scheme: scheme) {
            SettingsRow(
                title: "Clipboard history",
                detail: "Keep the last \(ClipboardHistory.maximumEntryCount) texts you copy on this Mac to find them in the launcher. Passwords that apps mark as private are never saved, and turning this off deletes the history.",
                scheme: scheme
            ) {
                VStack(alignment: .trailing, spacing: 6) {
                    Toggle("Clipboard history", isOn: $history.isEnabled)
                        .labelsHidden()
                        .toggleStyle(BeaconToggleStyle(scheme: scheme))
                        .accessibilityIdentifier("clipboardHistoryToggle")

                    Button("Clear history", action: history.clear)
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                        .disabled(history.entries.isEmpty)
                        .accessibilityIdentifier("clearClipboardHistoryButton")
                }
            }
        }
    }
}
