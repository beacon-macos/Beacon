import Foundation

/// Splits what a program writes into characters and the commands between them, without knowing what they do.
nonisolated struct TerminalParser: Equatable, Sendable {
    enum Event: Equatable {
        case character(Unicode.Scalar)
        /// A control character, such as Return.
        case control(UInt8)
        /// `ESC` and a character, with the one between them if there is any.
        case escape(Character, intermediate: Character?)
        case controlSequence(ControlSequence)
    }

    /// `ESC [`, parameters, and the character that tells what to do with them.
    struct ControlSequence: Equatable {
        let final: Character
        /// `?`, `>`, and similar mark sequences that are not a part of the standard.
        var prefix: Character?
        var intermediates = ""
        /// Values are separated by semicolons, and the parts of one value by colons. Missing ones are 0, so there is
        /// always at least one.
        var values = [[0]]

        /// The first part of a value, or 0 when there are fewer values.
        func value(_ index: Int) -> Int {
            values.indices.contains(index) ? values[index].first ?? 0 : 0
        }
    }

    private enum State: Equatable {
        case text
        case escape
        case escapeIntermediate(UInt8)
        case controlSequence
        /// The text of an operating system command, a device control string, and similar, which is ignored.
        case string
        case stringEscape
    }

    private static let maximumParameterLength = 256

    private var state = State.text
    private var parameters: [UInt8] = []
    /// The bytes of a character that has not arrived completely.
    private var pendingCharacter: [UInt8] = []

    /// Returns what the byte completes, if anything.
    mutating func parse(_ byte: UInt8) -> Event? {
        switch state {
        case .string:
            if byte == 0x07 { state = .text }
            if byte == 0x1B { state = .stringEscape }
            return nil
        case .stringEscape where byte == UInt8(ascii: "\\"):
            state = .text
            return nil
        case .stringEscape:
            state = .escape
        default:
            break
        }

        // Control characters work even inside a sequence.
        if byte < 0x20 || byte == 0x7F {
            return parseControl(byte)
        }
        switch state {
        case .text:
            return parseText(byte)
        case .escape:
            return parseEscape(byte)
        case .escapeIntermediate(let intermediate):
            if (0x20...0x2F).contains(byte) { return nil }
            state = .text
            return .escape(Self.character(byte), intermediate: Self.character(intermediate))
        case .controlSequence:
            guard (0x40...0x7E).contains(byte) else {
                if parameters.count < Self.maximumParameterLength { parameters.append(byte) }
                return nil
            }
            state = .text
            return .controlSequence(controlSequence(endingWith: byte))
        case .string, .stringEscape:
            return nil
        }
    }

    private mutating func parseControl(_ byte: UInt8) -> Event? {
        pendingCharacter.removeAll(keepingCapacity: true)
        switch byte {
        case 0x18, 0x1A:
            state = .text
            return nil
        case 0x1B:
            state = .escape
            return nil
        default:
            return .control(byte)
        }
    }

    private mutating func parseText(_ byte: UInt8) -> Event? {
        if byte < 0x80 {
            pendingCharacter.removeAll(keepingCapacity: true)
            return .character(Unicode.Scalar(byte))
        }
        if byte >= 0xC0 { pendingCharacter.removeAll(keepingCapacity: true) }
        pendingCharacter.append(byte)
        let length = switch pendingCharacter[0] {
        case 0xF0...: 4
        case 0xE0...: 3
        case 0xC0...: 2
        default: 1
        }
        guard pendingCharacter.count >= length else { return nil }
        defer { pendingCharacter.removeAll(keepingCapacity: true) }
        return String(decoding: pendingCharacter, as: UTF8.self).unicodeScalars.first.map(Event.character)
    }

    private mutating func parseEscape(_ byte: UInt8) -> Event? {
        switch byte {
        case UInt8(ascii: "["):
            parameters.removeAll(keepingCapacity: true)
            state = .controlSequence
        case UInt8(ascii: "]"), UInt8(ascii: "P"), UInt8(ascii: "X"), UInt8(ascii: "^"), UInt8(ascii: "_"):
            state = .string
        case 0x20...0x2F:
            state = .escapeIntermediate(byte)
        default:
            state = .text
            return .escape(Self.character(byte), intermediate: nil)
        }
        return nil
    }

    private func controlSequence(endingWith final: UInt8) -> ControlSequence {
        var sequence = ControlSequence(final: Self.character(final))
        var digits = parameters[...]
        if let first = digits.first, (0x3C...0x3F).contains(first) {
            sequence.prefix = Self.character(first)
            digits.removeFirst()
        }
        let isIntermediate = { (byte: UInt8) in (0x20...0x2F).contains(byte) }
        sequence.intermediates = String(decoding: digits.filter(isIntermediate), as: UTF8.self)
        sequence.values = String(decoding: digits.filter { !isIntermediate($0) }, as: UTF8.self)
            .split(separator: ";", omittingEmptySubsequences: false)
            .map { $0.split(separator: ":", omittingEmptySubsequences: false).map { min(Int($0) ?? 0, 65_535) } }
        return sequence
    }

    private static func character(_ byte: UInt8) -> Character {
        Character(Unicode.Scalar(byte))
    }
}
