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
            ForEach(installedExtension.settings) { setting in
                section(for: setting)
            }
        }
        .onAppear(perform: focusSelectedAddress)
        .onChange(of: model.selectedControl) { focusSelectedAddress() }
        .onChange(of: focusedSettingID) {
            if let focusedSettingID { model.select(.address(settingID: focusedSettingID)) }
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

    private func section(for setting: ExtensionManifest.Setting) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: setting.title, detail: detail(of: setting), scheme: scheme) {
                if model.savedAddress(of: setting.id) != nil {
                    Button("Remove") { model.activate(.removeAddress(settingID: setting.id)) }
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                        .accessibilityIdentifier("removeAddressButton")
                        .settingsControl(.removeAddress(settingID: setting.id), in: model)
                }
            }
            HStack(spacing: 10) {
                addressField(for: setting)
                Button("Save") { model.activate(.saveAddress(settingID: setting.id)) }
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    .accessibilityIdentifier("saveAddressButton")
                    .settingsControl(.saveAddress(settingID: setting.id), in: model)
            }
            if let error = model.addressErrors[setting.id] {
                BeaconErrorMessage(message: error, scheme: scheme)
                    .padding(.top, 10)
                    .accessibilityIdentifier("addressError")
            }
        }
        // Keeps the outline of a selected control inside the scroll view.
        .padding(.bottom, 4)
    }

    private func detail(of setting: ExtensionManifest.Setting) -> String {
        let host = model.savedAddress(of: setting.id)?.host()
        return [
            setting.description,
            host.map { "Sends data to \($0). Enter another address to replace it." }
                ?? "The extension sends data to this address."
        ].compactMap(\.self).joined(separator: "\n")
    }

    private func addressField(for setting: ExtensionManifest.Setting) -> some View {
        TextField(
            "https://",
            text: Binding(
                get: { model.typedAddress(of: setting.id) },
                set: { model.typeAddress($0, of: setting.id) }
            )
        )
        .textFieldStyle(.plain)
        .font(.beacon(12))
        .foregroundStyle(Color.beaconInk(scheme))
        .tint(Color.beaconAccent(scheme))
        .padding(.horizontal, 8)
        .frame(height: 24)
        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
        .focused($focusedSettingID, equals: setting.id)
        .accessibilityLabel(setting.title)
        .accessibilityIdentifier("addressField")
        .settingsControl(.address(settingID: setting.id), in: model)
    }

    private func focusSelectedAddress() {
        if case .address(let settingID) = model.selectedControl {
            focusedSettingID = settingID
        } else {
            focusedSettingID = nil
        }
    }
}
