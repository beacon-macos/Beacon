import SwiftUI

struct SettingsView: View {
    let model: SettingsModel
    let onClose: () -> Void

    private var scheme: ColorScheme {
        model.scheme
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsTitleBar(scheme: scheme, onClose: onClose)
            BeaconRule(scheme: scheme)
            SettingsTabBar(model: model)
            BeaconRule(scheme: scheme)
            ScrollViewReader { proxy in
                ScrollView {
                    section
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 24)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("settingsView")
                }
                .scrollBounceBehavior(.basedOnSize)
                .safeAreaPadding(.vertical, 10)
                .onChange(of: model.selectedControl) { _, control in
                    if let control { proxy.scrollTo(control) }
                }
            }
            .id(model.openExtension?.id ?? model.tab.rawValue)
            // The same height for every tab keeps the window still while switching.
            .frame(height: 280)
            BeaconRule(scheme: scheme)
            SettingsFooter(model: model)
        }
        .frame(width: 640)
        .fixedSize()
        .background(Color.beaconCanvas(scheme))
        .overlay {
            Rectangle()
                .strokeBorder(Color.beaconBorder(scheme))
                .allowsHitTesting(false)
        }
        .background(WindowAppearance(appearance: model.appearance.theme.appearance))
        .animation(.easeInOut(duration: 0.25), value: scheme)
    }

    @ViewBuilder
    private var section: some View {
        switch model.tab {
        case .general: GeneralSettingsSection(model: model)
        case .extensions:
            if let installedExtension = model.openExtension {
                ExtensionSettingsPage(installedExtension: installedExtension, model: model)
            } else {
                ExtensionSettingsSection(model: model)
            }
        case .clipboard: ClipboardSettingsSection(model: model)
        case .updates: UpdateSettingsSection(model: model)
        case .keyboard: KeyboardSettingsSection(scheme: scheme)
        }
    }
}

#Preview {
    SettingsView(dependencies: .preview) {}
}
