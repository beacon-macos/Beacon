import AppKit
import Testing
import UniformTypeIdentifiers
@testable import Beacon

@MainActor
struct ClipboardHistoryTests {

    @Test func copiedTextIsRecordedNewestFirstWithoutDuplicates() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }

        fixture.copy("one")
        fixture.copy("two")
        fixture.history.checkPasteboard()
        #expect(fixture.history.entries.map(\.text) == ["two", "one"])

        fixture.copy("one")
        #expect(fixture.history.entries.map(\.text) == ["one", "two"])
        #expect(fixture.history.entries.allSatisfy { $0.source == ClipboardFixture.source })
    }

    @Test func privateBlankFileAndOversizedCopiesAreSkipped() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }

        fixture.copy("hunter2", markedAs: [.concealed])
        fixture.copy("one-time code", markedAs: [.transient])
        fixture.copy(" \n\t ")
        fixture.copy("Report.pdf", markedAs: [.fileURL])
        fixture.copy(String(repeating: "a", count: ClipboardHistory.maximumTextLength + 1))
        #expect(fixture.history.entries.isEmpty)

        fixture.copy(String(repeating: "a", count: ClipboardHistory.maximumTextLength))
        #expect(fixture.history.entries.count == 1)
    }

    @Test func onlyTheNewestEntriesAreKept() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }

        for number in 1...(ClipboardHistory.maximumEntryCount + 5) {
            fixture.copy("item \(number)")
        }

        #expect(fixture.history.entries.count == ClipboardHistory.maximumEntryCount)
        #expect(fixture.history.entries.first?.text == "item \(ClipboardHistory.maximumEntryCount + 5)")
        #expect(fixture.history.entries.last?.text == "item 6")
    }

    @Test func historyIsSavedAndRestored() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }

        fixture.copy("one")
        fixture.copy("two")
        await fixture.expectSaved(["two", "one"])

        let restored = await fixture.restoredHistory()
        #expect(restored.entries.map(\.id) == fixture.history.entries.map(\.id))
        #expect(restored.entries.map(\.text) == ["two", "one"])
        #expect(restored.entries.allSatisfy { $0.source == ClipboardFixture.source })

        fixture.history.remove(try #require(fixture.history.entries.first))
        await fixture.expectSaved(["one"])

        fixture.history.clear()
        try await waitUntil { fixture.savedFiles.isEmpty && fixture.hasNoKeys }
    }

    @Test func turningHistoryOffDeletesItAndStopsRecording() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }

        fixture.copy("one")
        await fixture.expectSaved(["one"])

        fixture.history.isEnabled = false
        #expect(fixture.history.entries.isEmpty)
        try await waitUntil { fixture.savedFiles.isEmpty && fixture.hasNoKeys }

        fixture.copy("two")
        #expect(fixture.history.entries.isEmpty)
        let restored = await fixture.restoredHistory()
        #expect(!restored.isEnabled)
    }

    @Test func nothingIsRecordedBeforeTheSavedHistoryLoads() async throws {
        let fixture = try await ClipboardFixture(loads: false)
        defer { fixture.cleanUp() }
        try fixture.writeUnencryptedHistory(of: ["saved"])

        fixture.copy("early")
        fixture.history.copy("from Beacon")
        #expect(fixture.history.entries.isEmpty)

        await fixture.history.load()
        fixture.copy("late")
        #expect(fixture.history.entries.map(\.text) == ["late", "saved"])
    }

    @Test func searchMatchesEveryWordAnywhereInTheText() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }

        fixture.copy("Hello Wörld from Beacon")
        fixture.copy("first line\nsecond line with café")

        #expect(fixture.history.entries(matching: "").count == 2)
        #expect(fixture.history.entries(matching: "  beacon WORLD ").map(\.text) == ["Hello Wörld from Beacon"])
        #expect(fixture.history.entries(matching: "cafe second").map(\.text) == ["first line\nsecond line with café"])
        #expect(fixture.history.entries(matching: "hello cafe").isEmpty)
    }

    @Test func previewShowsTheTextOnOneLine() {
        #expect(ClipboardHistory.preview(of: "\n\n  first line\n\tsecond   line ") == "first line second line")
        #expect(ClipboardHistory.preview(of: String(repeating: "a", count: 1_000)).count == 300)
    }

    @Test func historyIsFreedWhileItsTimerRunsAndImagesArePrepared() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        weak var history: ClipboardHistory?
        do {
            let temporary = ClipboardHistory(defaults: fixture.defaults, pasteboard: fixture.pasteboard)
            history = temporary
            await temporary.start()
            fixture.copy(try ClipboardFixture.image(width: 500, height: 500, as: .tiff), as: .tiff)
            temporary.checkPasteboard()
        }
        try await waitUntil { history == nil }
    }
}
