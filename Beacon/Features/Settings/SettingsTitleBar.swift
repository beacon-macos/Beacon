import SwiftUI

/// Names the window, shows the version, and moves the window when dragged.
struct SettingsTitleBar: View {
    let scheme: ColorScheme
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .accessibilityHidden(true)
            Text("settings")
                .font(.beacon(13, weight: .semibold))
                .foregroundStyle(Color.beaconInk(scheme))
            Text("v\(appVersion)")
                .font(.beacon(11))
                .foregroundStyle(Color.beaconMuted(scheme))
                .accessibilityLabel("Version \(appVersion)")
            Spacer()
            CloseButton(scheme: scheme, action: onClose)
        }
        .padding(.leading, 24)
        .frame(height: 44)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }
}

private struct CloseButton: View {
    @State private var isHovered = false
    let scheme: ColorScheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isHovered ? Color.beaconInk(scheme) : Color.beaconMuted(scheme))
                .frame(width: 44, height: 44)
                .background(isHovered ? Color.beaconSelection(scheme) : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Close")
        .accessibilityLabel("Close")
        .accessibilityIdentifier("closeSettingsButton")
    }
}
