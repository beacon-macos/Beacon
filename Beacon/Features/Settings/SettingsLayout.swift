import SwiftUI

struct SettingsRow<Control: View>: View {
    let title: String
    let detail: String
    let scheme: ColorScheme
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.beacon(12.5, weight: .medium))
                    .foregroundStyle(Color.beaconInk(scheme))
                Text(detail)
                    .font(.beacon(11))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            control
        }
        .padding(.vertical, 14)
    }
}

extension View {
    func settingsControl(_ control: SettingsControl, in model: SettingsModel) -> some View {
        disabled(!model.isEnabled(control))
            .id(control)
            .selectionOutline(isSelected: model.selectedControl == control, scheme: model.scheme)
    }

    func selectionOutline(isSelected: Bool, scheme: ColorScheme) -> some View {
        accessibilityAddTraits(isSelected ? .isSelected : [])
            .overlay {
                if isSelected {
                    Rectangle()
                        .strokeBorder(Color.beaconAccent(scheme))
                        .padding(-3)
                        .allowsHitTesting(false)
                }
            }
    }
}
