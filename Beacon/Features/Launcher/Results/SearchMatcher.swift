import Foundation

nonisolated struct SearchMatch: Comparable {
    /// From the worst to the best.
    enum Kind: Int {
        case scatteredLetters
        case words
        case substring
        /// A word of the title starts with the query, or the query is the first letters of the title's words.
        case wordStart
        case prefix
        case exact
    }

    let kind: Kind
    var closeness = 0

    static func < (lhs: SearchMatch, rhs: SearchMatch) -> Bool {
        (lhs.kind.rawValue, lhs.closeness) < (rhs.kind.rawValue, rhs.closeness)
    }
}

nonisolated enum SearchMatcher {
    private static let scatteredLetterCloseness = 5
    private static let adjacentLetterCloseness = 16

    static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    static func match(query: String, title: String, subtitle: String = "") -> SearchMatch? {
        let normalizedTitle = normalized(title)
        if normalizedTitle == query { return SearchMatch(kind: .exact) }
        if normalizedTitle.hasPrefix(query) {
            return SearchMatch(kind: .prefix, closeness: -normalizedTitle.count)
        }
        if let wordIndex = indexOfWord(startingWith: query, in: title) {
            return SearchMatch(kind: .wordStart, closeness: -wordIndex)
        }
        if let range = normalizedTitle.range(of: query) {
            let position = normalizedTitle.distance(from: normalizedTitle.startIndex, to: range.lowerBound)
            return SearchMatch(kind: .substring, closeness: -position)
        }

        let normalizedSubtitle = normalized(subtitle)
        if query.split(whereSeparator: \.isWhitespace).allSatisfy({
            normalizedTitle.contains($0) || normalizedSubtitle.contains($0)
        }) {
            return SearchMatch(kind: .words)
        }
        return scatteredLettersCloseness(of: query, in: normalizedTitle)
            .map { SearchMatch(kind: .scatteredLetters, closeness: $0) }
    }

    private static func indexOfWord(startingWith query: String, in title: String) -> Int? {
        let wordStarts = wordStarts(in: title)
        if normalized(String(wordStarts.map { title[$0] })).hasPrefix(query) { return 0 }
        return wordStarts.firstIndex { normalized(String(title[$0...])).hasPrefix(query) }
    }

    private static func wordStarts(in title: String) -> [String.Index] {
        var previous: Character?
        return title.indices.filter { index in
            let character = title[index]
            defer { previous = character }
            guard character.isLetter || character.isNumber else { return false }
            guard let previous, previous.isLetter || previous.isNumber else { return true }
            return character.isUppercase && !previous.isUppercase
        }
    }

    private static func scatteredLettersCloseness(of query: String, in title: String) -> Int? {
        var queryIndex = query.startIndex
        var closeness = 0
        var lastMatch: String.Index?
        for index in title.indices where queryIndex < query.endIndex {
            if title[index] == query[queryIndex] {
                let isAdjacent = lastMatch.map { title.index(after: $0) == index } ?? false
                closeness += isAdjacent ? adjacentLetterCloseness : scatteredLetterCloseness
                lastMatch = index
                query.formIndex(after: &queryIndex)
            }
        }
        return queryIndex == query.endIndex ? closeness : nil
    }
}

extension SearchMatcher {
    private typealias RankedResult = (index: Int, result: LauncherResult, match: SearchMatch)

    @MainActor static func bestMatches(in results: [LauncherResult], for query: String) -> [LauncherResult] {
        matches(in: results, for: query)
            .sorted { lhs, rhs in
                lhs.match == rhs.match
                    ? lhs.result.title.localizedStandardCompare(rhs.result.title) == .orderedAscending
                    : lhs.match > rhs.match
            }
            .map(\.result)
    }

    @MainActor static func filtered(_ results: [LauncherResult], by query: String) -> [LauncherResult] {
        guard !query.isEmpty else { return results }
        return matches(in: results, for: query)
            .sorted { $0.match == $1.match ? $0.index < $1.index : $0.match > $1.match }
            .map(\.result)
    }

    @MainActor private static func matches(in results: [LauncherResult], for query: String) -> [RankedResult] {
        results.enumerated().compactMap { index, result in
            match(query: query, title: result.title, subtitle: result.searchableSubtitle)
                .map { (index, result, $0) }
        }
    }
}
