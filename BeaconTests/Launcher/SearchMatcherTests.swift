import Foundation
import Testing
@testable import Beacon

struct SearchMatcherTests {
    @Test func normalizationIgnoresCaseWhitespaceAndDiacritics() {
        #expect(SearchMatcher.normalized("  ČalCulator  ") == "calculator")
    }

    @Test(arguments: [
        ("notes", "Notes", SearchMatch.Kind.exact),
        ("not", "Notes", .prefix),
        ("code", "Visual Studio Code", .wordStart),
        ("studio code", "Visual Studio Code", .wordStart),
        ("vsc", "Visual Studio Code", .wordStart),
        ("vs", "Visual Studio Code", .wordStart),
        ("ddg", "DuckDuckGo", .wordStart),
        ("term", "iTerm", .wordStart),
        ("beta", "T3 Code (Beta)", .wordStart),
        ("ecran", "Capture d’Écran", .wordStart),
        ("code", "Xcode", .substring),
        ("code visual", "Visual Studio Code", .words),
        ("sset", "System Settings", .scatteredLetters)
    ])
    func titleMatchHasTheBestKindThatApplies(query: String, title: String, kind: SearchMatch.Kind) {
        #expect(SearchMatcher.match(query: query, title: title)?.kind == kind)
    }

    @Test func scatteredLettersMustBeInOrderAndInTheTitle() {
        #expect(SearchMatcher.match(query: "zzz", title: "System Settings") == nil)
        #expect(SearchMatcher.match(query: "tess", title: "Set") == nil)
        #expect(SearchMatcher.match(query: "vsc", title: "VPN Proxy Master", subtitle: "Application") == nil)
    }

    @Test func subtitleMatchesWordsButNotScatteredLetters() {
        let subtitle = "Find and copy text you copied before"
        #expect(SearchMatcher.match(query: "copy", title: "Clipboard History", subtitle: subtitle)?.kind == .words)
        #expect(SearchMatcher.match(query: "history text", title: "Clipboard History", subtitle: subtitle)?.kind == .words)
        #expect(SearchMatcher.match(query: "fcb", title: "Clipboard History", subtitle: subtitle) == nil)
    }

    @Test func betterKindOfMatchWinsWhateverTheCloseness() {
        #expect(SearchMatch(kind: .prefix, closeness: -100) > SearchMatch(kind: .wordStart, closeness: 0))
        #expect(SearchMatch(kind: .words) > SearchMatch(kind: .scatteredLetters, closeness: 500))
        #expect(SearchMatch(kind: .prefix, closeness: -4) > SearchMatch(kind: .prefix, closeness: -5))
    }

    @Test(arguments: [
        ("code", ["Visual Studio Code", "Xcode"]),
        ("vsc", ["Visual Studio Code"]),
        ("cat", ["Podcasts"]),
        ("c", ["Calendar", "Visual Studio Code", "Xcode", "Podcasts", "Quick Notes"]),
        ("notes", ["Notes", "Notes Exporter", "Quick Notes"]),
        ("s", [
            "System Settings", "Visual Studio Code", "Notes", "Notes Exporter", "Podcasts", "Quick Notes",
            "VPN Proxy Master"
        ])
    ])
    @MainActor func applicationsAreRankedByTheirNames(query: String, expected: [String]) {
        let applications = [
            "Calendar", "Notes", "Notes Exporter", "Podcasts", "Quick Notes", "System Settings",
            "Visual Studio Code", "VPN Proxy Master", "Xcode"
        ].map(application)
        #expect(SearchMatcher.bestMatches(in: applications, for: query).map(\.title) == expected)
    }

    @Test @MainActor func tiesAreAlphabeticalOrKeepTheOriginalOrder() {
        let applications = ["System Settings", "Beacon Settings"].map(application)
        #expect(SearchMatcher.bestMatches(in: applications, for: "set").map(\.title)
            == ["Beacon Settings", "System Settings"])
        #expect(SearchMatcher.filtered(applications, by: "set") == applications)
        #expect(SearchMatcher.filtered(applications, by: "") == applications)
    }

    @MainActor private func application(named name: String) -> LauncherResult {
        let url = URL(filePath: "/Applications/\(name).app")
        return .application(IndexedApplication(InstalledApplication(url: url), icon: nil))
    }
}
