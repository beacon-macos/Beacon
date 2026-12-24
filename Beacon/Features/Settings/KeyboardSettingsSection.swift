import SwiftUI

/// Lists the launcher's keys.
struct KeyboardSettingsSection: View {
    let scheme: ColorScheme

    var body: some View {
        SettingsSection(title: "Keyboard", scheme: scheme) {
            VStack(spacing: 0) {
                ForEach(Array(keyboardHints.enumerated()), id: \.offset) { index, hint in
                    if index > 0 {
                        BeaconRule(scheme: scheme)
                    }
                    HStack {
                        Text(hint.action)
                            .font(.beacon(12))
                            .foregroundStyle(Color.beaconInk(scheme))
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(hint.keys, id: \.self) { key in
                                KeyCap(key: key, scheme: scheme)
                            }
                        }
                    }
                    .padding(.vertical, 7)
                }
            }
        }
    }

    private var keyboardHints: [(action: String, keys: [String])] {
        [
            ("Open selection", ["↩"]),
            ("Move selection", ["↑", "↓"]),
            ("Add or remove favorite", ["⌘", "K"]),
            ("Rearrange favorites", ["⌥", "↑", "↓"]),
            ("Go back or close Beacon", ["esc"])
        ]
    }
}
