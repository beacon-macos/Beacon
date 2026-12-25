import SwiftUI

/// The settings that one extension declares in its manifest.
struct ExtensionSettingsPage: View {
    @FocusState private var focusedSettingID: String?
    let installedExtension: InstalledExtension
    let model: SettingsModel

    private var scheme: ColorScheme {
        model.scheme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            backButton
            if installedExtension.hasLiveCommands {
                triggerSection
            }
            ForEach(installedExtension.settings) { setting in
                section(for: setting)
            }
        }
        .onAppear(perform: focusSelectedSetting)
        .onChange(of: model.selectedControl) { focusSelectedSetting() }
        .onChange(of: focusedSettingID) {
            if let focusedSettingID { model.select(.extensionSetting(id: focusedSettingID)) }
        }
    }

    private var backButton: some View {
        Button {
            _ = model.goBack()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .bold))
                Text(installedExtension.manifest.name)
                    .font(.beacon(12.5, weight: .semibold))
            }
            .foregroundStyle(Color.beaconAccent(scheme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 10)
        .accessibilityLabel("\(installedExtension.manifest.name). Back to extensions")
        .accessibilityIdentifier("extensionSettingsBackButton")
    }

    private var triggerSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(
                title: "Run commands",
                detail: "After a short pause, or when you press Return.",
                scheme: scheme
            ) {
                BeaconPicker(
                    title: "Run commands",
                    options: LiveCommandTrigger.allCases,
                    selection: Binding { model.liveCommandTrigger } set: { model.select($0) },
                    scheme: scheme,
                    name: \.displayName
                )
                .accessibilityIdentifier("liveCommandTriggerPicker")
                .settingsControl(.liveCommandTrigger, in: model)
            }
            error(of: ExtensionSettings.triggerID)
        }
    }

    @ViewBuilder
    private func error(of settingID: String) -> some View {
        if let error = model.settingErrors[settingID] {
            BeaconErrorMessage(message: error, scheme: scheme)
                .padding(.top, 10)
                .accessibilityIdentifier("extensionSettingError")
        }
    }

    private func section(for setting: ExtensionManifest.Setting) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: setting.title, detail: detail(of: setting), scheme: scheme) {
                if model.savedValue(of: setting.id) != nil {
                    Button("Remove") { model.activate(.removeExtensionSetting(id: setting.id)) }
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                        .accessibilityIdentifier("removeExtensionSettingButton")
                        .settingsControl(.removeExtensionSetting(id: setting.id), in: model)
                }
            }
            HStack(spacing: 10) {
                field(for: setting)
                Button("Save") { model.activate(.saveExtensionSetting(id: setting.id)) }
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    .accessibilityIdentifier("saveExtensionSettingButton")
                    .settingsControl(.saveExtensionSetting(id: setting.id), in: model)
            }
            error(of: setting.id)
        }
        // Keeps the outline of a selected control inside the scroll view.
        .padding(.bottom, 4)
    }

    private func detail(of setting: ExtensionManifest.Setting) -> String {
        guard let value = model.savedValue(of: setting.id) else {
            return setting.description ?? "The extension needs it to work."
        }
        return switch setting.type {
        case .url: "Sends data to \(URL(string: value)?.host() ?? ""). Enter another address to replace it."
        case .secret: "Saved. Enter another one to replace it."
        }
    }

    private func field(for setting: ExtensionManifest.Setting) -> some View {
        let text = Binding(
            get: { model.typedValue(of: setting.id) },
            set: { model.type($0, of: setting.id) }
        )
        return Group {
            switch setting.type {
            case .url: TextField("https://", text: text)
            case .secret: SecureField("", text: text)
            }
        }
        .textFieldStyle(.plain)
        .font(.beacon(12))
        .foregroundStyle(Color.beaconInk(scheme))
        .tint(Color.beaconAccent(scheme))
        .padding(.horizontal, 8)
        .frame(height: 24)
        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
        .focused($focusedSettingID, equals: setting.id)
        .accessibilityLabel(setting.title)
        .accessibilityIdentifier("extensionSettingField-\(setting.id)")
        .settingsControl(.extensionSetting(id: setting.id), in: model)
    }

    private func focusSelectedSetting() {
        if case .extensionSetting(let settingID) = model.selectedControl {
            focusedSettingID = settingID
        } else {
            focusedSettingID = nil
        }
    }
}
