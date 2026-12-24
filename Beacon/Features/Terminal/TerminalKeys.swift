import AppKit

/// What the shell gets for keys that are pressed together with ⌃, and for some others.
nonisolated enum ControlCharacter {
    static let interrupt: Character = "\u{3}"
    static let endOfInput: Character = "\u{4}"
    static let endOfLine: Character = "\u{5}"
    static let clearScreen: Character = "\u{C}"
    static let returnKey: Character = "\r"
    static let clearLine: Character = "\u{15}"
    static let escape: Character = "\u{1B}"
    static let delete: Character = "\u{7F}"
}

/// Turns key presses into what a terminal sends to its program.
enum TerminalKeys {
    /// Returns `nil` for keys that mean nothing to a terminal.
    static func input(for event: NSEvent, usesApplicationCursorKeys: Bool) -> String? {
        let modifiers = event.modifierFlags
        if let specialKey = event.specialKey,
           let input = input(for: specialKey, modifiers: modifiers, usesApplicationCursorKeys: usesApplicationCursorKeys) {
            return input
        }
        guard let characters = event.characters, !characters.isEmpty,
              !characters.unicodeScalars.contains(where: { (0xF700...0xF8FF).contains($0.value) }) else { return nil }
        return characters
    }

    /// Lines end with Return, and a program that asks for it can tell pasted text from typed keys.
    static func input(forPasted text: String, isBracketed: Bool) -> String {
        let text = text
            .replacingOccurrences(of: "\r\n", with: "\r")
            .replacingOccurrences(of: "\n", with: "\r")
            // Otherwise pasted text could end the brackets itself and press keys.
            .replacingOccurrences(of: "\u{1B}", with: "")
        return isBracketed ? "\u{1B}[200~\(text)\u{1B}[201~" : text
    }

    private static func input(
        for key: NSEvent.SpecialKey, modifiers: NSEvent.ModifierFlags, usesApplicationCursorKeys: Bool
    ) -> String? {
        let hasOption = modifiers.contains(.option)
        switch key {
        case .carriageReturn, .enter, .newline: return hasOption ? "\u{1B}\r" : "\r"
        case .delete, .backspace: return hasOption ? "\u{1B}\u{7F}" : "\u{7F}"
        case .tab: return "\t"
        case .backTab: return "\u{1B}[Z"
        // As in Terminal, these move by words.
        case .leftArrow where modifiers.isOnly(.option): return "\u{1B}b"
        case .rightArrow where modifiers.isOnly(.option): return "\u{1B}f"
        default: break
        }

        let modifier = 1 + (modifiers.contains(.shift) ? 1 : 0) + (hasOption ? 2 : 0)
            + (modifiers.contains(.control) ? 4 : 0)
        if let letter = letterKeys[key] {
            if modifier > 1 { return "\u{1B}[1;\(modifier)\(letter)" }
            let isFunctionKey = ["P", "Q", "R", "S"].contains(letter)
            return (usesApplicationCursorKeys || isFunctionKey ? "\u{1B}O" : "\u{1B}[") + letter
        }
        if let number = numberKeys[key] {
            return modifier > 1 ? "\u{1B}[\(number);\(modifier)~" : "\u{1B}[\(number)~"
        }
        return nil
    }

    private static let letterKeys: [NSEvent.SpecialKey: String] = [
        .upArrow: "A", .downArrow: "B", .rightArrow: "C", .leftArrow: "D", .home: "H", .end: "F",
        .f1: "P", .f2: "Q", .f3: "R", .f4: "S"
    ]

    private static let numberKeys: [NSEvent.SpecialKey: Int] = [
        .insert: 2, .deleteForward: 3, .pageUp: 5, .pageDown: 6,
        .f5: 15, .f6: 17, .f7: 18, .f8: 19, .f9: 20, .f10: 21, .f11: 23, .f12: 24
    ]
}

private extension NSEvent.ModifierFlags {
    func isOnly(_ modifier: NSEvent.ModifierFlags) -> Bool {
        intersection([.shift, .control, .option, .command]) == modifier
    }
}
