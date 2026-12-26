nonisolated extension TerminalScreen {
    enum Color: Hashable, Sendable {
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
                let (color, followingCount) = Self.color(from: parts, followedBy: values[index...])
                index += followingCount
                if code == 38 { foreground = color }
                if code == 48 { background = color }
            default: break
            }
        }
    }

    /// Without colons, the parts of the color are the values that follow.
    private static func color(
        from parts: [Int], followedBy values: ArraySlice<[Int]>
    ) -> (color: TerminalScreen.Color?, followingCount: Int) {
        guard parts.count < 2 else { return (color(from: Array(parts.dropFirst())), 0) }
        let count = switch values.first?.first {
        case 5: 2
        case 2: 4
        default: 1
        }
        return (color(from: values.prefix(count).map { $0.first ?? 0 }), count)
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
