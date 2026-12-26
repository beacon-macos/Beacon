import Foundation

nonisolated struct TerminalParser: Equatable, Sendable {
    enum Event: Equatable {
        case character(Unicode.Scalar)
        case control(UInt8)
        case escape(Character, intermediate: Character?)
        case controlSequence(ControlSequence)
    }

    enum ControlByte {
        static let bell: UInt8 = 0x07
        static let backspace: UInt8 = 0x08
        static let tab: UInt8 = 0x09
        static let lineFeed: UInt8 = 0x0A
        static let verticalTab: UInt8 = 0x0B
        static let formFeed: UInt8 = 0x0C
        static let carriageReturn: UInt8 = 0x0D
        static let cancel: UInt8 = 0x18
        static let substitute: UInt8 = 0x1A
        static let escape: UInt8 = 0x1B
        static let delete: UInt8 = 0x7F
    }

    struct ControlSequence: Equatable {
        let final: Character
        var prefix: Character?
        var intermediates = ""
        /// Values are separated by semicolons, and the parts of one value by colons. Missing ones are 0, so there is
        /// always at least one.
        var values = [[0]]

        func value(_ index: Int) -> Int {
            values.indices.contains(index) ? values[index].first ?? 0 : 0
        }
    }

    private enum State: Equatable {
        case text
        case escape
        case escapeIntermediate(UInt8)
        case controlSequence
        case string
        case stringEscape
    }

    private static let maximumParameterLength = 256
    private static let maximumValue = 65_535
    private static let intermediateBytes: ClosedRange<UInt8> = 0x20...0x2F
    private static let prefixBytes: ClosedRange<UInt8> = 0x3C...0x3F
    private static let finalBytes: ClosedRange<UInt8> = 0x40...0x7E

    private var state = State.text
    private var parameters: [UInt8] = []
    private var pendingCharacter: [UInt8] = []

    mutating func parse(_ byte: UInt8) -> Event? {
        switch state {
        case .string:
            if byte == ControlByte.bell { state = .text }
            if byte == ControlByte.escape { state = .stringEscape }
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
        if byte < 0x20 || byte == ControlByte.delete {
            return parseControl(byte)
        }
        switch state {
        case .text:
            return parseText(byte)
        case .escape:
            return parseEscape(byte)
        case .escapeIntermediate(let intermediate):
            if Self.intermediateBytes.contains(byte) { return nil }
            state = .text
            return .escape(Self.character(byte), intermediate: Self.character(intermediate))
        case .controlSequence:
            guard Self.finalBytes.contains(byte) else {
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
        case ControlByte.cancel, ControlByte.substitute:
            state = .text
            return nil
        case ControlByte.escape:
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
        guard pendingCharacter.count >= Self.encodedLength(startingWith: pendingCharacter[0]) else { return nil }
        defer { pendingCharacter.removeAll(keepingCapacity: true) }
        return String(decoding: pendingCharacter, as: UTF8.self).unicodeScalars.first.map(Event.character)
    }

    private static func encodedLength(startingWith byte: UInt8) -> Int {
        switch byte {
        case 0xF0...: 4
        case 0xE0...: 3
        case 0xC0...: 2
        default: 1
        }
    }

    private mutating func parseEscape(_ byte: UInt8) -> Event? {
        switch byte {
        case UInt8(ascii: "["):
            parameters.removeAll(keepingCapacity: true)
            state = .controlSequence
        case UInt8(ascii: "]"), UInt8(ascii: "P"), UInt8(ascii: "X"), UInt8(ascii: "^"), UInt8(ascii: "_"):
            state = .string
        case Self.intermediateBytes:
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
        if let first = digits.first, Self.prefixBytes.contains(first) {
            sequence.prefix = Self.character(first)
            digits.removeFirst()
        }
        sequence.intermediates = String(decoding: digits.filter(Self.intermediateBytes.contains), as: UTF8.self)
        sequence.values = String(decoding: digits.filter { !Self.intermediateBytes.contains($0) }, as: UTF8.self)
            .split(separator: ";", omittingEmptySubsequences: false)
            .map { value in
                value.split(separator: ":", omittingEmptySubsequences: false)
                    .map { min(Int($0) ?? 0, Self.maximumValue) }
            }
        return sequence
    }

    private static func character(_ byte: UInt8) -> Character {
        Character(Unicode.Scalar(byte))
    }
}
