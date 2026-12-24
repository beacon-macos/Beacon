import AppKit
import SwiftUI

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

enum BeaconTint {
    case blue
    case green
    case clay
    case sand
}
