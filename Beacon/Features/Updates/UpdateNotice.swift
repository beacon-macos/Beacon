import SwiftUI

struct UpdateNotice: View {
    let version: String
    let scheme: ColorScheme
    let onOpenChangelog: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("Beacon was updated to \(version).")
                .foregroundStyle(Color.beaconInk(scheme))
            Spacer()
            Button("What’s New", action: onOpenChangelog)
                .buttonStyle(BeaconButtonStyle(scheme: scheme))
                .accessibilityIdentifier("openChangelogButton")
        }
        .font(.beacon(11.5))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("updateNotice")
    }
}
