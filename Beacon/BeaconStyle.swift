import AppKit
import SwiftUI

// Shared look of the launcher and settings: monospaced text, square corners, and one-pixel borders.

extension Font {
    static func beacon(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// A one-pixel separator that matches the borders.
struct BeaconRule: View {
    let scheme: ColorScheme

    var body: some View {
        Rectangle()
            .fill(Color.beaconBorder(scheme))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// One keyboard key in a square frame. Special keys use SF Symbols, which stay clear at small sizes.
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
        case "⌘": "Command"
        case "⌥": "Option"
        case "⌫": "Delete"
        case "esc": "Escape"
        default: key
        }
    }
}

/// The keys to press and what they do.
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
    let scheme: ColorScheme

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, scheme: scheme)
    }

    private struct StyledButton: View {
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false
        let configuration: Configuration
        let scheme: ColorScheme

        var body: some View {
            configuration.label
                .font(.beacon(11.5))
                .foregroundStyle(Color.beaconInk(scheme))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(isHovered || configuration.isPressed ? Color.beaconSelection(scheme) : .clear)
                .overlay(
                    Rectangle().strokeBorder(
                        configuration.isPressed ? Color.beaconAccent(scheme) : Color.beaconBorder(scheme)
                    )
                )
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.45)
                .fixedSize()
                .onHover { isHovered = $0 && isEnabled }
        }
    }
}

/// A square on/off switch that assistive technologies still see as a standard toggle.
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

/// One option of a square segmented control.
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

/// A palette entry with a value for each appearance.
struct BeaconColor {
    let light: UInt32
    let dark: UInt32

    static let canvas = BeaconColor(light: 0xFAFAFA, dark: 0x16181D)
    static let selection = BeaconColor(light: 0xE6E8EC, dark: 0x262A32)
    static let border = BeaconColor(light: 0xD0D3D9, dark: 0x2F343E)
    static let ink = BeaconColor(light: 0x22252B, dark: 0xDCE0E5)
    static let muted = BeaconColor(light: 0x5C616C, dark: 0x8D94A1)
    static let accent = BeaconColor(light: 0x3B5FCC, dark: 0x74ADE8)
    static let error = BeaconColor(light: 0xB3362B, dark: 0xE5847C)
    static let green = BeaconColor(light: 0x3F7A34, dark: 0xA1C181)
    static let clay = BeaconColor(light: 0xA8501F, dark: 0xD99A6C)
    static let sand = BeaconColor(light: 0x86650B, dark: 0xDEC184)

    func color(_ scheme: ColorScheme) -> Color {
        Color(nsColor: Self.nsColor(scheme == .dark ? dark : light))
    }

    /// Follows the appearance of the view or window that draws it.
    var dynamicNSColor: NSColor {
        let lightColor = Self.nsColor(light)
        let darkColor = Self.nsColor(dark)
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? darkColor : lightColor
        }
    }

    private static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    static func beaconCanvas(_ scheme: ColorScheme) -> Color { BeaconColor.canvas.color(scheme) }
    static func beaconSelection(_ scheme: ColorScheme) -> Color { BeaconColor.selection.color(scheme) }
    static func beaconBorder(_ scheme: ColorScheme) -> Color { BeaconColor.border.color(scheme) }
    static func beaconInk(_ scheme: ColorScheme) -> Color { BeaconColor.ink.color(scheme) }
    static func beaconMuted(_ scheme: ColorScheme) -> Color { BeaconColor.muted.color(scheme) }
    static func beaconAccent(_ scheme: ColorScheme) -> Color { BeaconColor.accent.color(scheme) }
    static func beaconError(_ scheme: ColorScheme) -> Color { BeaconColor.error.color(scheme) }

    static func beaconTint(_ token: BeaconTint, _ scheme: ColorScheme) -> Color {
        switch token {
        case .blue: return BeaconColor.accent.color(scheme)
        case .green: return BeaconColor.green.color(scheme)
        case .clay: return BeaconColor.clay.color(scheme)
        case .sand: return BeaconColor.sand.color(scheme)
        }
    }
}
