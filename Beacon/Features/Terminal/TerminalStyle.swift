nonisolated extension TerminalScreen {
    enum Color: Hashable, Sendable {
        /// One of 256 colors, of which the first 16 belong to the theme.
        case indexed(UInt8)
        case rgb(UInt32)
    }

    struct Style: Hashable, Sendable {
        var foreground: Color?
        var background: Color?
        var isBold = false
        var isFaint = false
        var isItalic = false
        var isUnderlined = false
        var isInverse = false
        var isHidden = false
        var isStruckThrough = false
    }
}

nonisolated extension TerminalScreen.Style {
    /// Applies the values of the sequence that ends with `m`.
    mutating func apply(_ values: [[Int]]) {
        var index = 0
        while index < values.count {
            let parts = values[index]
            let code = parts.first ?? 0
            index += 1
            switch code {
            case 0: self = Self()
            case 1: isBold = true
            case 2: isFaint = true
            case 3: isItalic = true
            case 4: isUnderlined = parts.count < 2 || parts[1] != 0
            case 7: isInverse = true
            case 8: isHidden = true
            case 9: isStruckThrough = true
            case 21: isUnderlined = true
            case 22:
                isBold = false
                isFaint = false
            case 23: isItalic = false
            case 24: isUnderlined = false
            case 27: isInverse = false
            case 28: isHidden = false
            case 29: isStruckThrough = false
            case 30...37: foreground = .indexed(UInt8(code - 30))
            case 39: foreground = nil
            case 40...47: background = .indexed(UInt8(code - 40))
            case 49: background = nil
            case 90...97: foreground = .indexed(UInt8(code - 90 + 8))
            case 100...107: background = .indexed(UInt8(code - 100 + 8))
            // The text, the background, and the underline, whose color is not shown.
            case 38, 48, 58:
                let color: TerminalScreen.Color?
                if parts.count > 1 {
                    color = Self.color(from: Array(parts.dropFirst()))
                } else {
                    // Without colons, the parts of the color are the next values.
                    let rest = values[index...].map { $0.first ?? 0 }
                    let length = rest.first == 5 ? 2 : rest.first == 2 ? 4 : 1
                    color = Self.color(from: Array(rest.prefix(length)))
                    index = min(index + length, values.count)
                }
                if code == 38 { foreground = color }
                if code == 48 { background = color }
            default: break
            }
        }
    }

    /// `5;n` or `2;r;g;b`, which may have a color space before the red part when colons separate it.
    private static func color(from parts: [Int]) -> TerminalScreen.Color? {
        if parts.first == 5, parts.count >= 2 {
            return .indexed(UInt8(clamping: parts[1]))
        }
        guard parts.first == 2, parts.count >= 4 else { return nil }
        return .rgb(parts.suffix(3).reduce(0) { $0 << 8 | UInt32(UInt8(clamping: $1)) })
    }
}
