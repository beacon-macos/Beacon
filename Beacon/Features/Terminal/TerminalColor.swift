import AppKit

extension TerminalScreen.Color {
    /// Black, red, green, yellow, blue, magenta, cyan, and white, and then their bright variants.
    private static let themeColors = [
        BeaconColor(light: 0x22252B, dark: 0x3B414D), .error, .green, .sand,
        .accent, BeaconColor(light: 0x8A3FA0, dark: 0xB477CF), BeaconColor(light: 0x24788A, dark: 0x6EB4BF),
        BeaconColor(light: 0xB8BCC4, dark: 0xDCE0E5),
        .muted, BeaconColor(light: 0xC9453A, dark: 0xF09A92), BeaconColor(light: 0x4C8F3F, dark: 0xB4D494), .clay,
        BeaconColor(light: 0x4C72E0, dark: 0x8FC0F2), BeaconColor(light: 0x9E50B5, dark: 0xC990E2),
        BeaconColor(light: 0x2E8C9F, dark: 0x87CBD6), BeaconColor(light: 0xD0D3D9, dark: 0xFFFFFF)
    ].map(\.dynamicNSColor)

    /// The 256 colors are those of xterm, except for the first 16.
    var nsColor: NSColor {
        switch self {
        case .rgb(let value):
            return Self.nsColor(red: value >> 16 & 0xFF, green: value >> 8 & 0xFF, blue: value & 0xFF)
        case .indexed(let index) where index < 16:
            return Self.themeColors[Int(index)]
        case .indexed(let index) where index < 232:
            // A cube with six steps for each part.
            let index = UInt32(index) - 16
            let parts = [index / 36, index / 6 % 6, index % 6].map { $0 == 0 ? 0 : 55 + $0 * 40 }
            return Self.nsColor(red: parts[0], green: parts[1], blue: parts[2])
        case .indexed(let index):
            // From nearly black to nearly white.
            let gray = 8 + (UInt32(index) - 232) * 10
            return Self.nsColor(red: gray, green: gray, blue: gray)
        }
    }

    private static func nsColor(red: UInt32, green: UInt32, blue: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }
}
