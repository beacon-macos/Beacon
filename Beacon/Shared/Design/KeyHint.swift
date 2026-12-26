import SwiftUI

struct KeyCap: View {
    private static let namedKeys: [String: (symbolName: String?, accessibilityName: String)] = [
        "↩": ("return", "Return"),
        "↑": ("arrow.up", "Up Arrow"),
        "↓": ("arrow.down", "Down Arrow"),
        "←": ("arrow.left", "Left Arrow"),
        "→": ("arrow.right", "Right Arrow"),
        "⌘": ("command", "Command"),
        "⌥": ("option", "Option"),
        "⌫": ("delete.left", "Delete"),
        "esc": (nil, "Escape")
    ]

    let key: String
    let scheme: ColorScheme

    var body: some View {
        Group {
            if let symbolName = Self.namedKeys[key]?.symbolName {
                Image(systemName: symbolName)
                    .font(.system(size: 9, weight: .medium))
            } else {
                Text(key)
                    .font(.beacon(10.5))
            }
        }
        .foregroundStyle(Color.beaconInk(scheme))
        .padding(.horizontal, 4)
        .frame(minWidth: 20, minHeight: 18)
        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.namedKeys[key]?.accessibilityName ?? key)
    }
}

struct KeyHint: View {
    let keys: [String]
    let action: String
    let scheme: ColorScheme

    init(_ keys: String..., action: String, scheme: ColorScheme) {
        self.keys = keys
        self.action = action
        self.scheme = scheme
    }

    static func switchAction(isOn: Bool) -> String {
        isOn ? "turn off" : "turn on"
    }

    var body: some View {
        HStack(spacing: 7) {
            HStack(spacing: 3) {
                ForEach(keys, id: \.self) { key in
                    KeyCap(key: key, scheme: scheme)
                }
            }
            Text(action)
                .foregroundStyle(Color.beaconMuted(scheme))
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
