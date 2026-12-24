import Foundation

/// How well a result matches what the person typed. A better kind of match always comes first.
nonisolated struct SearchMatch: Comparable {
    /// From the worst to the best.
    enum Kind: Int {
        /// The letters of the query are in the title in the same order, with others between them.
        case scatteredLetters
        /// Every word of the query is somewhere in the title or the subtitle.
        case words
        case substring
        /// A word of the title starts with the query, or the query is the first letters of the title's words.
        case wordStart
        case prefix
        case exact
    }

    let kind: Kind
    /// Compares matches of the same kind. The higher one is better.
    var closeness = 0

    static func < (lhs: SearchMatch, rhs: SearchMatch) -> Bool {
        (lhs.kind.rawValue, lhs.closeness) < (rhs.kind.rawValue, rhs.closeness)
    }
}

/// Compares what the person typed with result titles and subtitles, ignoring case and diacritics.
nonisolated enum SearchMatcher {
    static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    /// Returns the best match of a normalized, non-empty query, or `nil` without one.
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

    /// The position of the first word from which the title continues with the query. Initials count as the first word.
    private static func indexOfWord(startingWith query: String, in title: String) -> Int? {
        let wordStarts = wordStarts(in: title)
        if normalized(String(wordStarts.map { title[$0] })).hasPrefix(query) { return 0 }
        return wordStarts.firstIndex { normalized(String(title[$0...])).hasPrefix(query) }
    }

    /// Words start after spaces and punctuation, and at capital letters inside names such as “DuckDuckGo”.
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

    /// Letters that follow each other count more. Returns `nil` when some letters are missing.
    private static func scatteredLettersCloseness(of query: String, in title: String) -> Int? {
        var queryIndex = query.startIndex
        var closeness = 0
        var lastMatch: String.Index?
        for index in title.indices where queryIndex < query.endIndex {
            if title[index] == query[queryIndex] {
                closeness += lastMatch.map { title.index(after: $0) == index ? 16 : 5 } ?? 5
                lastMatch = index
                query.formIndex(after: &queryIndex)
            }
        }
        return queryIndex == query.endIndex ? closeness : nil
    }
}

extension SearchMatcher {
    private typealias RankedResult = (index: Int, result: LauncherResult, match: SearchMatch)

    /// The results that match the normalized query, best first. Ties are in alphabetical order.
    @MainActor static func bestMatches(in results: [LauncherResult], for query: String) -> [LauncherResult] {
        matches(in: results, for: query)
            .sorted { lhs, rhs in
                lhs.match == rhs.match
                    ? lhs.result.title.localizedStandardCompare(rhs.result.title) == .orderedAscending
                    : lhs.match > rhs.match
            }
            .map(\.result)
    }

    /// Like `bestMatches`, but keeps the original order for ties and when nothing is typed.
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
