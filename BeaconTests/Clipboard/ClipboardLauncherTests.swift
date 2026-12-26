import AppKit
import Testing
import UniformTypeIdentifiers
@testable import Beacon

@MainActor
struct ClipboardLauncherTests {

    @Test func launcherPagePastesTheSelectedEntryAfterDismissing() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = fixture.makeLauncher(workspace: workspace)
        var dismissalCount = 0
        model.onDismiss = {
            #expect(workspace.pasteCount == 0)
            dismissalCount += 1
        }
        fixture.copy("alpha")
        fixture.copy("beta")

        model.query = "clipboard history"
        try #require(model.results.first?.id == LauncherResultID.clipboardHistory)
        model.runSelected()
        #expect(model.isShowingClipboardHistory)
        #expect(model.query.isEmpty)
        #expect(model.results.map(\.title) == ["beta", "alpha"])
        #expect(model.results.allSatisfy { $0.subtitle.hasPrefix("Safari · ") })
        #expect(dismissalCount == 0)

        model.moveSelection(by: 1)
        model.runSelected()
        #expect(dismissalCount == 1)
        #expect(workspace.pasteCount == 1)
        #expect(fixture.pasteboard.string(forType: .string) == "alpha")
        #expect(fixture.history.entries.map(\.text) == ["alpha", "beta"])
        #expect(fixture.history.entries.first?.source == ClipboardFixture.source)
    }

    @Test func launcherPageFiltersAndDeletesEntries() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let model = fixture.makeLauncher()
        fixture.copy("alpha")
        fixture.copy("beta")

        model.openClipboardHistory()
        #expect(!model.chooseOption(.toggleFavorite))
        model.query = "alp"
        #expect(model.results.map(\.title) == ["alpha"])

        #expect(model.removeSelectedClipboardEntry())
        #expect(model.results.isEmpty)
        #expect(fixture.history.entries.map(\.text) == ["beta"])
        #expect(!model.removeSelectedClipboardEntry())

        fixture.copy("gamma")
        model.query = ""
        #expect(model.results.map(\.title) == ["gamma", "beta"])

        model.toggleOptions()
        #expect(model.optionsMenu?.options.map(\.title) == ["Copy", "Delete"])
        model.moveSelection(by: 1)
        model.runSelected()
        #expect(model.optionsMenu == nil)
        #expect(model.results.map(\.title) == ["beta"])

        model.goBack()
        #expect(!model.isShowingPage)
        #expect(!model.removeSelectedClipboardEntry())
    }

    @Test func copiedCalculationIsRecordedFromBeacon() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let model = LauncherModel(
            defaults: fixture.defaults,
            clipboardHistory: fixture.history,
            locale: Locale(identifier: "en_US")
        )

        model.query = "2+2"
        try #require(model.results.first?.id == LauncherResultID.calculation)
        model.runSelected()

        #expect(fixture.pasteboard.string(forType: .string) == "4")
        #expect(fixture.history.entries.map(\.text) == ["4"])
        #expect(fixture.history.entries.first?.source?.name == "Beacon")
    }

    @Test func launcherPagePastesTheSelectedImage() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = fixture.makeLauncher(workspace: workspace)
        let png = try ClipboardFixture.image()
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        fixture.copy("text")

        model.openClipboardHistory()
        model.query = "image"
        #expect(model.results.map(\.title) == ["Image 4 × 3"])
        #expect(model.results.first?.thumbnail != nil)
        model.runSelected()
        #expect(model.imagePreview != nil)
        try await waitUntil { model.imagePreview?.image != nil }
        #expect(workspace.pasteCount == 0)
        #expect(fixture.pasteboard.string(forType: .string) == "text")
        model.runSelected()
        try await waitUntil { workspace.pasteCount == 1 }
        #expect(fixture.pasteboard.data(forType: .png) == png)

        #expect(model.chooseOption(.copyClipboardEntry(try #require(fixture.history.entries.first))))
        try await Task.sleep(for: .milliseconds(100))
        #expect(workspace.pasteCount == 1)
        #expect(model.chooseOption(.pasteClipboardEntry(try #require(fixture.history.entries.first))))
        try await waitUntil { workspace.pasteCount == 2 }
    }

    @Test func pressingReturnAgainPastesTheImageOnlyOnce() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = fixture.makeLauncher(workspace: workspace)
        fixture.copy(try ClipboardFixture.image(), as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        model.openClipboardHistory()

        for expectedCount in 1...2 {
            model.selectResult(at: 0)
            model.runSelected()
            model.runSelected()
            model.runSelected()
            try await waitUntil { workspace.pasteCount >= expectedCount }
            try await Task.sleep(for: .milliseconds(100))
            #expect(workspace.pasteCount == expectedCount)
        }
    }

    @Test func imagePreviewClosesWithoutLeavingThePage() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let model = fixture.makeLauncher()
        fixture.copy("text")
        fixture.copy(try ClipboardFixture.image(), as: .png)
        try await waitUntil { fixture.history.entries.count == 2 }
        model.openClipboardHistory()

        let ways: [(LauncherModel) -> Void] = [
            { $0.goBack() },
            { $0.moveSelection(by: 1) },
            { $0.query = "i" },
            { $0.closeImagePreview() }
        ]
        for close in ways {
            model.query = ""
            model.selectResult(at: 0)
            model.runSelected()
            #expect(model.imagePreview != nil)
            close(model)
            #expect(model.imagePreview == nil)
            #expect(model.isShowingClipboardHistory)
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.imagePreview == nil)
        #expect(model.errorMessage == nil)
    }

    @Test func imagePreviewStaysOnItsImageWhenTheHistoryChanges() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let workspace = WorkspaceSpy()
        let model = fixture.makeLauncher(workspace: workspace)
        let png = try ClipboardFixture.image()
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        model.openClipboardHistory()
        model.runSelected()

        fixture.copy("copied meanwhile")
        #expect(model.selectedResult?.title == "Image 4 × 3")
        model.runSelected()
        try await waitUntil { workspace.pasteCount == 1 }
        #expect(fixture.pasteboard.data(forType: .png) == png)

        model.selectResult(at: 0)
        model.runSelected()
        model.deleteSelected()
        #expect(model.imagePreview == nil)
        #expect(fixture.history.entries.map(\.text) == ["copied meanwhile"])
    }

    @Test func unreadableImageShowsAnErrorInsteadOfThePreview() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let model = fixture.makeLauncher()
        fixture.copy(try ClipboardFixture.image(), as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        await fixture.history.waitUntilSaved()
        let id = try #require(fixture.history.entries.first?.id.uuidString)
        try FileManager.default.removeItem(at: #require(fixture.savedFiles.first { $0.lastPathComponent == id }))

        model.openClipboardHistory()
        model.runSelected()
        try await waitUntil { model.errorMessage != nil }
        #expect(model.imagePreview == nil)
    }
}
