import Foundation
import Testing
@testable import Beacon

struct SearchMatcherTests {
    @Test func normalizationIgnoresCaseWhitespaceAndDiacritics() {
        #expect(SearchMatcher.normalized("  ČalCulator  ") == "calculator")
    }

    @Test func matchScoreRanksExactAndPrefixMatchesFirst() {
        let exact = SearchMatcher.matchScore(query: "notes", candidate: "notes")
        let prefix = SearchMatcher.matchScore(query: "notes", candidate: "notes application")
        let contains = SearchMatcher.matchScore(query: "notes", candidate: "open notes application")

        #expect(exact != nil)
        #expect(prefix != nil)
        #expect(contains != nil)
        #expect(exact! > prefix!)
        #expect(prefix! > contains!)
    }

    @Test func fuzzyMatchAcceptsOrderedCharactersOnly() {
        #expect(SearchMatcher.matchScore(query: "sset", candidate: "system settings") != nil)
        #expect(SearchMatcher.matchScore(query: "zzz", candidate: "system settings") == nil)
    }
}
