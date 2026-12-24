import SwiftUI

/// A setting with its explanation on the left and its control on the right.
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
    /// Disables the control while it has nothing to do, and frames it while the keyboard selects it.
    func settingsControl(_ control: SettingsControl, in model: SettingsModel) -> some View {
        let isSelected = model.selectedControl == control
        return disabled(!model.isEnabled(control))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .overlay {
                if isSelected {
                    Rectangle()
                        .strokeBorder(Color.beaconAccent(model.scheme))
                        .padding(-3)
                        .allowsHitTesting(false)
                }
            }
    }
}
