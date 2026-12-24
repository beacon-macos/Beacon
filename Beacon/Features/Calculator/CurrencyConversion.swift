import Foundation

nonisolated struct CurrencyConversion: Equatable, Sendable {
    let amount: Double
    let source: String
    let target: String

    /// Reads `[currency] amount [currency] [word] [currency] [word]`. The words around the target can be
    /// anything, such as `in`, `в`, or `en`, which is what makes any language work.
    static func parse(
        _ query: String,
        names: CurrencyNames,
        localCurrency: String?,
        locale: Locale = .current
    ) -> CurrencyConversion? {
        let text = CurrencyNames.normalized(query)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "=?")))
        guard let amountStart = text.firstIndex(where: { Calculator.isDecimalDigit($0) || $0 == "(" }) else {
            return nil
        }
        let amountEnd = text[amountStart...].firstIndex { !isAmountCharacter($0) } ?? text.endIndex
        guard let amount = Calculator.evaluate(
            String(text[amountStart..<amountEnd]),
            locale: locale,
            requiresOperator: false
        ) else { return nil }

        let prefix = text[..<amountStart].trimmingCharacters(in: .whitespaces)
        let words = text[amountEnd...].split(whereSeparator: \.isWhitespace).map(String.init)
        let parser = Parser(names: names, localCurrency: localCurrency)

        if !prefix.isEmpty {
            // Only symbols lead the amount, so searches such as `top 10` don't read the code TOP.
            guard prefix.contains(where: { !$0.isLetter }),
                  let source = names.currency(named: prefix, preferring: localCurrency),
                  let target = parser.target(in: words[...], source: source) else { return nil }
            return CurrencyConversion(amount: amount, source: source, target: target)
        }
        guard !words.isEmpty else { return nil }
        for sourceLength in 1...min(3, words.count) {
            guard let source = names.currency(named: words[..<sourceLength].joined(separator: " "), preferring: localCurrency),
                  let target = parser.target(in: words[sourceLength...], source: source) else { continue }
            return CurrencyConversion(amount: amount, source: source, target: target)
        }
        if words.count == 1, let (source, target) = parser.unsegmentedCurrencies(in: Array(words[0])) {
            return CurrencyConversion(amount: amount, source: source, target: target)
        }
        return nil
    }

    static func format(_ amount: Double, locale: Locale = .current, usesGrouping: Bool = true) -> String {
        let grouping: NumberFormatStyleConfiguration.Grouping = usesGrouping ? .automatic : .never
        if amount != 0, abs(amount) < 1 {
            return amount.formatted(.number.precision(.significantDigits(1...4)).grouping(grouping).locale(locale))
        }
        return amount.formatted(.number.precision(.fractionLength(2)).grouping(grouping).locale(locale))
    }

    private static func isAmountCharacter(_ character: Character) -> Bool {
        Calculator.isDecimalDigit(character) || character.isWhitespace || ".,+-−*×·/÷^%()'’_".contains(character)
    }

    private struct Parser {
        let names: CurrencyNames
        let localCurrency: String?

        func target(in words: ArraySlice<String>, source: String) -> String? {
            guard !words.isEmpty else {
                return localCurrency == source ? nil : localCurrency
            }
            var candidates = [words]
            if words.count >= 2 {
                candidates.append(words.dropFirst())
                candidates.append(words.dropLast())
            }
            if words.count >= 3 {
                candidates.append(words.dropFirst().dropLast())
            }
            let phrases = candidates.filter { $0.count <= 3 }.map { $0.joined(separator: " ") }
            return phrases.lazy.compactMap { names.currency(exactlyNamed: $0, preferring: localCurrency) }.first
                ?? phrases.lazy.compactMap { names.currency(named: $0, preferring: localCurrency) }.first
        }

        /// Handles languages written without spaces, such as `美元换人民币`.
        func unsegmentedCurrencies(in characters: [Character]) -> (source: String, target: String)? {
            for sourceEnd in stride(from: characters.count, through: 1, by: -1) {
                guard let source = names.currency(exactlyNamed: String(characters[..<sourceEnd]), preferring: localCurrency) else {
                    continue
                }
                let rest = characters[sourceEnd...]
                if rest.isEmpty {
                    guard let localCurrency, localCurrency != source else { return nil }
                    return (source, localCurrency)
                }
                for targetStart in rest.indices.prefix(3) {
                    if let target = names.currency(exactlyNamed: String(rest[targetStart...]), preferring: localCurrency) {
                        return (source, target)
                    }
                }
            }
            return nil
        }
    }
}
