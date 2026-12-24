import SwiftUI

/// Lists the keys of the launcher and of the settings.
struct KeyboardSettingsSection: View {
    let scheme: ColorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            KeyList(
                title: "launcher",
                hints: [
                    ("Open selection", ["↩"]),
                    ("Move selection", ["↑", "↓"]),
                    ("Toggle favorite", ["⌘", "K"]),
                    ("Rearrange favorites", ["⌥", "↑", "↓"]),
                    ("Go back or close", ["esc"])
                ],
                scheme: scheme
            )
            KeyList(
                title: "settings",
                hints: [
                    ("Switch tab", ["←", "→"]),
                    ("Open a tab", ["⌘", "1–\(SettingsTab.allCases.count)"]),
                    ("Move selection", ["↑", "↓"]),
                    ("Change setting", ["↩"]),
                    ("Close settings", ["esc"])
                ],
                scheme: scheme
            )
        }
        .padding(.vertical, 14)
    }
}

private struct KeyList: View {
    let title: String
    let hints: [(action: String, keys: [String])]
    let scheme: ColorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.beacon(11.5, weight: .semibold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(Array(hints.enumerated()), id: \.offset) { index, hint in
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
