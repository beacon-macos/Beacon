import SwiftUI

struct SettingsFooter: View {
    let model: SettingsModel

    private var scheme: ColorScheme {
        model.scheme
    }

    var body: some View {
        HStack(spacing: 18) {
            if model.isRecordingShortcut {
                Spacer()
                KeyHint("esc", action: "cancel", scheme: scheme)
            } else {
                hints
                Spacer()
                KeyHint("esc", action: model.openExtension == nil ? "close" : "back", scheme: scheme)
            }
        }
        .font(.beacon(11))
        .padding(.horizontal, 24)
        .frame(height: 34)
    }

    @ViewBuilder
    private var hints: some View {
        if let control = model.selectedControl {
            KeyHint("↑", "↓", action: "move", scheme: scheme)
            if control == .theme || control == .liveCommandTrigger {
                KeyHint("←", "→", action: "choose", scheme: scheme)
            } else if model.isEnabled(control) {
                KeyHint("↩", action: returnAction(for: control), scheme: scheme)
            }
            KeyHint("⌘", "1–\(SettingsTab.allCases.count)", action: "switch tab", scheme: scheme)
        } else {
            KeyHint("←", "→", action: "switch tab", scheme: scheme)
            if !model.controls.isEmpty {
                KeyHint("↓", action: "select setting", scheme: scheme)
            }
        }
    }

    private func returnAction(for control: SettingsControl) -> String {
        switch control {
        case .theme, .liveCommandTrigger: "choose"
        case .shortcut: "record"
        case .resetShortcut: "reset"
        case .manageExtensions, .extensionSettings: "open"
        case .extensionSetting, .saveExtensionSetting: "save"
        case .removeExtensionSetting: "remove"
        case .clipboardHistory: KeyHint.switchAction(isOn: model.clipboardHistory.isEnabled)
        case .clearClipboardHistory: "clear"
        case .automaticUpdates: KeyHint.switchAction(isOn: model.updater.automaticallyInstallsUpdates)
        case .openAtLogin: KeyHint.switchAction(isOn: model.loginItem.isEnabled)
        case .update: updateAction
        }
    }

    private var updateAction: String {
        guard model.updater.release != nil else { return "check" }
        return model.updater.canInstallUpdate ? "update" : "download"
    }
}
