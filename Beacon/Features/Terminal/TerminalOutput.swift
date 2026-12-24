import Foundation

/// Turns the bytes that a command writes into plain text, the way it would look in a terminal.
///
/// Colors and other escape sequences are dropped. A progress bar that rewrites its line stays a single line, and what
/// programs such as vim draw on a screen of their own is left out.
nonisolated struct TerminalOutput {
    static let maximumLength = 100_000
    private static let tabWidth = 8

    private enum State {
        case text
        /// After ESC, which starts every sequence.
        case escape
        /// After ESC and an intermediate byte, as in the character set selection `ESC ( B`.
        case escapeIntermediate
        /// After `ESC [`, up to a final byte such as the `m` of a color.
        case controlSequence
        /// After `ESC ]`, up to BEL or `ESC \`, as in window titles and links.
        case operatingSystemCommand
    }

    private var state = State.text
    private var finishedLines: [UInt8] = []
    /// The last line, which can still change: programs move back in it and write over what is there.
    private var currentLine: [Character] = []
    private var column = 0
    /// The bytes of a character that has not arrived completely.
    private var pendingCharacter: [UInt8] = []
    private var isAlternateScreen = false
    private var parameters: [UInt8] = []
    private(set) var isTruncated = false

    var text: String {
        String(decoding: finishedLines, as: UTF8.self) + String(currentLine)
    }

    mutating func append(_ data: Data) {
        for byte in data {
            append(byte)
        }
        truncate()
    }

    private mutating func append(_ byte: UInt8) {
        switch state {
        case .text:
            appendText(byte)
        case .escape:
            parameters.removeAll(keepingCapacity: true)
            state = switch byte {
            case UInt8(ascii: "["): .controlSequence
            // Device control strings end in the same way.
            case UInt8(ascii: "]"), UInt8(ascii: "P"): .operatingSystemCommand
            case 0x20...0x2F: .escapeIntermediate
            default: .text
            }
        case .escapeIntermediate:
            if !(0x20...0x2F).contains(byte) { state = .text }
        case .controlSequence:
            if (0x40...0x7E).contains(byte) {
                state = .text
                performControlSequence(byte)
            } else if parameters.count < 32 {
                parameters.append(byte)
            }
        case .operatingSystemCommand:
            if byte == 0x07 { state = .text }
            if byte == 0x1B { state = .escape }
        }
    }

    private mutating func performControlSequence(_ final: UInt8) {
        let parameter = String(decoding: parameters, as: UTF8.self)
        let count = max(Int(parameter) ?? 1, 1)
        switch final {
        case UInt8(ascii: "h"), UInt8(ascii: "l"):
            if ["?1049", "?1047", "?47"].contains(parameter) {
                isAlternateScreen = final == UInt8(ascii: "h")
            }
        case _ where isAlternateScreen:
            break
        case UInt8(ascii: "C"):
            column = min(column + count, Self.maximumLength)
        case UInt8(ascii: "D"):
            column = max(column - count, 0)
        case UInt8(ascii: "G"):
            column = min(count - 1, Self.maximumLength)
        case UInt8(ascii: "K"), UInt8(ascii: "J"):
            if ["", "0"].contains(parameter), column < currentLine.count {
                currentLine.removeSubrange(column...)
            } else if parameter == "2" {
                currentLine.removeAll()
            }
        case UInt8(ascii: "P"):
            guard column < currentLine.count else { return }
            currentLine.removeSubrange(column..<min(column + count, currentLine.count))
        case UInt8(ascii: "@"):
            guard column < currentLine.count else { return }
            currentLine.insert(contentsOf: repeatElement(" ", count: min(count, Self.maximumLength)), at: column)
        default:
            break
        }
    }

    private mutating func appendText(_ byte: UInt8) {
        guard byte != 0x1B else {
            state = .escape
            return
        }
        guard !isAlternateScreen else { return }
        switch byte {
        case UInt8(ascii: "\n"):
            finishedLines += String(currentLine).utf8
            finishedLines.append(byte)
            currentLine.removeAll(keepingCapacity: true)
            column = 0
        case UInt8(ascii: "\r"):
            column = 0
        case UInt8(ascii: "\t"):
            repeat { put(" ") } while column % Self.tabWidth != 0
        case 0x08:
            column = max(column - 1, 0)
        case 0x00..<0x20, 0x7F:
            break
        case 0x20..<0x80:
            pendingCharacter.removeAll(keepingCapacity: true)
            put(Character(Unicode.Scalar(byte)))
        default:
            appendPartOfCharacter(byte)
        }
    }

    private mutating func appendPartOfCharacter(_ byte: UInt8) {
        if byte >= 0xC0 { pendingCharacter.removeAll(keepingCapacity: true) }
        pendingCharacter.append(byte)
        let length = switch pendingCharacter[0] {
        case 0xF0...: 4
        case 0xE0...: 3
        case 0xC0...: 2
        default: 1
        }
        guard pendingCharacter.count >= length else { return }
        let text = String(decoding: pendingCharacter, as: UTF8.self)
        pendingCharacter.removeAll(keepingCapacity: true)
        // An accent and similar belong to the character before them.
        if column > 0, column <= currentLine.count {
            let combined = String(currentLine[column - 1]) + text
            if combined.count == 1 {
                currentLine[column - 1] = Character(combined)
                return
            }
        }
        text.forEach { put($0) }
    }

    /// Writes over the character at the cursor, or adds one to the end of the line.
    private mutating func put(_ character: Character) {
        if column < currentLine.count {
            currentLine[column] = character
        } else {
            currentLine += repeatElement(" ", count: column - currentLine.count)
            currentLine.append(character)
        }
        column += 1
    }

    /// Keeps the end of a long output, starting with a whole line when there is one.
    private mutating func truncate() {
        if currentLine.count > Self.maximumLength {
            let excess = currentLine.count - Self.maximumLength
            currentLine.removeFirst(excess)
            column = max(column - excess, 0)
            isTruncated = true
        }
        let excess = finishedLines.count + currentLine.count - Self.maximumLength
        guard excess > 0 else { return }
        isTruncated = true
        let lineEnd = finishedLines.dropFirst(excess - 1).firstIndex(of: UInt8(ascii: "\n"))
        finishedLines.removeFirst(lineEnd.map { $0 + 1 } ?? finishedLines.count)
    }
}
