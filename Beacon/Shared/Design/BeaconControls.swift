import SwiftUI

struct BeaconRule: View {
    let scheme: ColorScheme

    var body: some View {
        Rectangle()
            .fill(Color.beaconBorder(scheme))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

struct KeyCap: View {
    let key: String
    let scheme: ColorScheme

    var body: some View {
        Group {
            if let symbolName {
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
        .accessibilityLabel(accessibilityName)
    }

    private var symbolName: String? {
        switch key {
        case "↩": "return"
        case "↑": "arrow.up"
        case "↓": "arrow.down"
        case "←": "arrow.left"
        case "→": "arrow.right"
        case "⌘": "command"
        case "⌥": "option"
        case "⌫": "delete.left"
        default: nil
        }
    }

    private var accessibilityName: String {
        switch key {
        case "↩": "Return"
        case "↑": "Up Arrow"
        case "↓": "Down Arrow"
        case "←": "Left Arrow"
        case "→": "Right Arrow"
        case "⌘": "Command"
        case "⌥": "Option"
        case "⌫": "Delete"
        case "esc": "Escape"
        default: key
        }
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

struct BeaconTag: View {
    let title: String
    let scheme: ColorScheme

    var body: some View {
        Text(title)
            .font(.beacon(10.5))
            .foregroundStyle(Color.beaconMuted(scheme))
            .padding(.horizontal, 6)
            .frame(height: 18)
            .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
            .fixedSize()
    }
}

struct BeaconErrorMessage: View {
    let message: String
    let scheme: ColorScheme

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.beacon(11.5))
            .foregroundStyle(Color.beaconError(scheme))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .overlay(Rectangle().strokeBorder(Color.beaconError(scheme).opacity(0.5)))
    }
}

struct BeaconButtonStyle: ButtonStyle {
    var isSelected = false
    let scheme: ColorScheme

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, isSelected: isSelected, scheme: scheme)
    }

    private struct StyledButton: View {
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false
        let configuration: Configuration
        let isSelected: Bool
        let scheme: ColorScheme

        var body: some View {
            configuration.label
                .font(.beacon(11.5))
                .foregroundStyle(isSelected ? Color.beaconCanvas(scheme) : Color.beaconInk(scheme))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(background)
                .overlay(
                    Rectangle().strokeBorder(
                        isSelected || configuration.isPressed ? Color.beaconAccent(scheme) : Color.beaconBorder(scheme)
                    )
                )
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.45)
                .fixedSize()
                .onHover { isHovered = $0 && isEnabled }
        }

        private var background: Color {
            if isSelected { return .beaconAccent(scheme) }
            return isHovered || configuration.isPressed ? .beaconSelection(scheme) : .clear
        }
    }
}

struct BeaconToggleStyle: ToggleStyle {
    let scheme: ColorScheme

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 0) {
                BeaconSegment(title: "off", isSelected: !configuration.isOn, scheme: scheme)
                BeaconSegment(title: "on", isSelected: configuration.isOn, scheme: scheme)
            }
            .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) {
                configuration.label
            }
            .toggleStyle(.switch)
        }
    }
}

struct BeaconSegment: View {
    let title: String
    let isSelected: Bool
    let scheme: ColorScheme

    var body: some View {
        Text(title)
            .font(.beacon(11.5, weight: isSelected ? .semibold : .regular))
            .foregroundStyle(isSelected ? Color.beaconCanvas(scheme) : Color.beaconMuted(scheme))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(isSelected ? Color.beaconAccent(scheme) : .clear)
            .contentShape(Rectangle())
    }
}
