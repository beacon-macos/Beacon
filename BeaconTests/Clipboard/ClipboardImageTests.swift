import AppKit
import Testing
import UniformTypeIdentifiers
@testable import Beacon

@MainActor
struct ClipboardImageTests {

    @Test func copiedImageIsRecordedOnceAndCopiedBack() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let png = try ClipboardFixture.image(width: 400, height: 300, as: .png)
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.count == 1 }
        fixture.copy("text")
        fixture.copy(png, as: .png)
        try await waitUntil { fixture.history.entries.first?.image != nil }
        #expect(fixture.history.entries.count == 2)

        let entry = try #require(fixture.history.entries.first)
        #expect(entry.image?.title == "Image 400 × 300")
        #expect(NSImage(data: try #require(entry.image?.thumbnail)) != nil)
        await fixture.history.waitUntilSaved()
        #expect(fixture.savedFiles.count == 3)

        fixture.copy("later")
        let restored = await fixture.restoredHistory()
        #expect(await restored.copyImage(of: entry))
        #expect(fixture.pasteboard.data(forType: .png) == png)
        #expect(restored.entries.first?.id == entry.id)
    }

    @Test func uncompressedImagesAreSavedAsPNG() async throws {
        let tiff = try ClipboardFixture.image(width: 400, height: 300, as: .tiff)
        let prepared = try #require(await ClipboardImage.prepare(tiff, type: .tiff))
        #expect(prepared.image.type == UTType.png.identifier)
        #expect(prepared.data.count < tiff.count)
        #expect(prepared.image.byteCount == prepared.data.count)
        #expect(await ClipboardImage.prepare(Data("not an image".utf8), type: .png) == nil)
    }

    @Test func imageIsPreferredOnlyToTheAddressNextToIt() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        let png = try ClipboardFixture.image()
        fixture.copy(png, as: .png, text: "A1\tB1")
        #expect(fixture.history.entries.map(\.text) == ["A1\tB1"])
        fixture.copy(png, as: .png, text: "https://example.com/image.png")
        try await waitUntil { fixture.history.entries.first?.image != nil }
    }

    @Test func privateImagesAreSkipped() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        fixture.pasteboard.declareTypes([.png, .concealed], owner: nil)
        fixture.pasteboard.setData(try ClipboardFixture.image(), forType: .png)
        fixture.history.checkPasteboard()
        await fixture.history.waitUntilSaved()
        #expect(fixture.history.entries.isEmpty)
        #expect(fixture.savedFiles.isEmpty)
    }

    @Test func imageCopiedJustBeforeClearingIsNotKept() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        fixture.copy(try ClipboardFixture.image(width: 1_000, height: 1_000, as: .tiff), as: .tiff)
        fixture.history.clear()
        await fixture.history.waitUntilSaved()
        #expect(fixture.history.entries.isEmpty)
        #expect(fixture.savedFiles.allSatisfy { $0.lastPathComponent == "Key" })
    }

    @Test func removedImageIsDeletedFromTheDisk() async throws {
        let fixture = try await ClipboardFixture()
        defer { fixture.cleanUp() }
        fixture.copy("text")
        fixture.copy(try ClipboardFixture.image(), as: .png)
        try await waitUntil { fixture.history.entries.count == 2 }
        let image = try #require(fixture.history.entries.first)

        fixture.history.remove(image)
        await fixture.history.waitUntilSaved()
        #expect(Set(fixture.savedFiles.map(\.lastPathComponent)) == ["Index", "Key"])
        #expect(await !fixture.history.copyImage(of: image))
    }
}
