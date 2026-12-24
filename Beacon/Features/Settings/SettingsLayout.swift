import SwiftUI

/// A titled group of settings.
struct SettingsSection<Content: View>: View {
    let title: String
    let scheme: ColorScheme
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(title.lowercased())
                    .font(.beacon(11.5, weight: .semibold))
                    .foregroundStyle(Color.beaconAccent(scheme))
                    .accessibilityAddTraits(.isHeader)
                BeaconRule(scheme: scheme)
            }

            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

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
