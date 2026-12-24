import AppKit
import Testing
@testable import Beacon

@MainActor
struct TerminalTranscriptTests {
    private func makeTranscript() throws -> (TerminalTranscript.Coordinator, NSTextView) {
        let coordinator = TerminalTranscript.Coordinator()
        coordinator.scrollView.frame = NSRect(x: 0, y: 0, width: 720, height: 400)
        coordinator.scrollView.tile()
        return (coordinator, try #require(coordinator.scrollView.documentView as? NSTextView))
    }

    @Test func changedAddedAndRemovedCommandsAreShown() throws {
        let (coordinator, textView) = try makeTranscript()
        var first = TerminalSession.Entry(command: "ls", directoryPath: "~")
        coordinator.show([first])
        #expect(textView.string == "~ ls\nRunning…\n")

        first.output.text = "a\nb\n"
        first.status = .exited(code: 0)
        let second = TerminalSession.Entry(command: "false", directoryPath: "~/b", status: .exited(code: 1))
        coordinator.show([first, second])
        #expect(textView.string == "~ ls\na\nb\n~/b false\nExit code 1\n")

        let third = TerminalSession.Entry(command: "sleep 9", directoryPath: "~", status: .stopped)
        coordinator.show([second, third])
        #expect(textView.string == "~/b false\nExit code 1\n~ sleep 9\nStopped\n")

        coordinator.show([])
        #expect(textView.string.isEmpty)
    }

    @Test func longOutputIsUpdatedQuicklyAndFollowed() throws {
        let (coordinator, textView) = try makeTranscript()
        var entry = TerminalSession.Entry(command: "seq", directoryPath: "~")
        let lines = (0..<15_000).map(String.init).joined(separator: "\n")

        let duration = ContinuousClock().measure {
            for number in 0..<20 {
                entry.output.text = lines + "\nend \(number)\n"
                coordinator.show([entry])
                textView.displayIfNeeded()
            }
        }
        // Commands publish their output up to 20 times a second.
        #expect(duration < .seconds(1), "\(duration)")
        // The height is an estimate until the whole text is laid out, but the end has to be visible right away.
        let layoutManager = try #require(textView.layoutManager)
        let glyphs = layoutManager.glyphRange(
            forBoundingRect: textView.visibleRect,
            in: try #require(textView.textContainer)
        )
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        #expect((textView.string as NSString).substring(with: characters).contains("\nend 19\n"))
    }
}
