import SwiftUI

struct ClipboardSettingsSection: View {
    let model: SettingsModel

    var body: some View {
        SettingsRow(
            title: "Clipboard history",
            detail: "Keep the last \(ClipboardHistory.maximumEntryCount) texts you copy on this Mac to find them in the launcher. Passwords that apps mark as private are never saved, and turning this off deletes the history.",
            scheme: model.scheme
        ) {
            VStack(alignment: .trailing, spacing: 8) {
                Toggle("Clipboard history", isOn: Bindable(model.clipboardHistory).isEnabled)
                    .labelsHidden()
                    .toggleStyle(BeaconToggleStyle(scheme: model.scheme))
                    .accessibilityIdentifier("clipboardHistoryToggle")
                    .settingsControl(.clipboardHistory, in: model)

                Button("Clear history") { model.activate(.clearClipboardHistory) }
                    .buttonStyle(BeaconButtonStyle(scheme: model.scheme))
                    .accessibilityIdentifier("clearClipboardHistoryButton")
                    .settingsControl(.clearClipboardHistory, in: model)
            }
        }
    }
}
