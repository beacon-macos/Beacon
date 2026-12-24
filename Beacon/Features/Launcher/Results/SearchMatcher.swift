import Foundation

/// Compares what the person typed with result titles, ignoring case and diacritics.
nonisolated enum SearchMatcher {
    static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    /// Scores exact matches first, then prefixes, substrings, and letters in the same order. Returns `nil` without a match.
    static func matchScore(query: String, candidate: String) -> Int? {
        guard !query.isEmpty else { return 0 }
        if candidate == query { return 1_000 }
        if candidate.hasPrefix(query) { return 800 - candidate.count }
        if let range = candidate.range(of: query) {
            return 600 - candidate.distance(from: candidate.startIndex, to: range.lowerBound)
        }

        var queryIndex = query.startIndex
        var score = 0
        var lastMatch: String.Index?
        for index in candidate.indices where queryIndex < query.endIndex {
            if candidate[index] == query[queryIndex] {
                score += lastMatch.map { candidate.index(after: $0) == index ? 16 : 5 } ?? 5
                lastMatch = index
                query.formIndex(after: &queryIndex)
            }
        }
        return queryIndex == query.endIndex ? score : nil
    }
}

extension SearchMatcher {
    private typealias Match = (index: Int, result: LauncherResult, score: Int)

    /// The results that match the normalized query, best first. Ties are in alphabetical order.
    @MainActor static func bestMatches(in results: [LauncherResult], for query: String) -> [LauncherResult] {
        matches(in: results, for: query)
            .sorted { lhs, rhs in
                lhs.score == rhs.score
                    ? lhs.result.title.localizedStandardCompare(rhs.result.title) == .orderedAscending
                    : lhs.score > rhs.score
            }
            .map(\.result)
    }

    /// Like `bestMatches`, but keeps the original order for ties and when nothing is typed.
    @MainActor static func filtered(_ results: [LauncherResult], by query: String) -> [LauncherResult] {
        guard !query.isEmpty else { return results }
        return matches(in: results, for: query)
            .sorted { $0.score == $1.score ? $0.index < $1.index : $0.score > $1.score }
            .map(\.result)
    }

    @MainActor private static func matches(in results: [LauncherResult], for query: String) -> [Match] {
        results.enumerated().compactMap { index, result in
            let candidate = normalized(result.title + " " + result.subtitle)
            return matchScore(query: query, candidate: candidate).map { (index, result, $0) }
        }
    }
}
