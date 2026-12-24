import AppKit
import SwiftUI

/// The text of the terminal page. A text view stays fast with long output that changes many times a second, which
/// SwiftUI's `Text` lays out as a whole each time.
struct TerminalTranscript: NSViewRepresentable {
    let entries: [TerminalSession.Entry]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        context.coordinator.scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.show(entries)
    }

    @MainActor
    final class Coordinator: NSObject {
        let scrollView = NSScrollView()
        private let textView = TranscriptTextView.make()
        private var shownEntries: [(entry: TerminalSession.Entry, length: Int)] = []
        /// Whether new output scrolls into view. Scrolling up to read earlier output turns it off.
        private var followsOutput = true

        override init() {
            super.init()
            scrollView.drawsBackground = false
            scrollView.hasVerticalScroller = true
            scrollView.documentView = textView
            textView.postsFrameChangedNotifications = true

            let center = NotificationCenter.default
            center.addObserver(
                self, selector: #selector(didScroll),
                name: NSScrollView.didLiveScrollNotification, object: scrollView
            )
            center.addObserver(
                self, selector: #selector(didResize),
                name: NSView.frameDidChangeNotification, object: textView
            )
        }

        /// Replaces only the text of the entries that changed.
        func show(_ entries: [TerminalSession.Entry]) {
            guard let storage = textView.textStorage else { return }
            if let newestID = entries.last?.id, newestID != shownEntries.last?.entry.id {
                followsOutput = true
            }

            storage.beginEditing()
            let ids = Set(entries.map(\.id))
            var location = 0
            shownEntries.removeAll { shown in
                guard !ids.contains(shown.entry.id) else {
                    location += shown.length
                    return false
                }
                storage.deleteCharacters(in: NSRange(location: location, length: shown.length))
                return true
            }

            location = 0
            for (index, entry) in entries.enumerated() {
                let shown = shownEntries.indices.contains(index) ? shownEntries[index] : nil
                if let shown, shown.entry == entry {
                    location += shown.length
                    continue
                }
                let text = entry.attributedText
                storage.replaceCharacters(in: NSRange(location: location, length: shown?.length ?? 0), with: text)
                if shown == nil {
                    shownEntries.append((entry, text.length))
                } else {
                    shownEntries[index] = (entry, text.length)
                }
                location += text.length
            }
            storage.endEditing()
            scrollToEndIfNeeded()
        }

        @objc private func didScroll() {
            followsOutput = scrollView.contentView.bounds.maxY >= textView.frame.maxY - 20
        }

        @objc private func didResize() {
            scrollToEndIfNeeded()
        }

        private func scrollToEndIfNeeded() {
            guard followsOutput else { return }
            textView.scrollToEndOfDocument(nil)
        }
    }
}

/// Lets the person select and copy text, and passes everything they type to the search field.
private final class TranscriptTextView: NSTextView {
    static func make() -> TranscriptTextView {
        // TextKit 1 can lay out only the visible part of a long text and still knows where its end is.
        let textView = TranscriptTextView(usingTextLayoutManager: false)
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isEditable = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 14, height: 14)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = .width
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.setAccessibilityIdentifier("terminalOutput")
        textView.setAccessibilityLabel("Terminal output")
        return textView
    }

    override func keyDown(with event: NSEvent) {
        guard let window, let field = window.contentView?.firstEditableTextField,
              window.makeFirstResponder(field) else {
            super.keyDown(with: event)
            return
        }
        // Focusing the field selects its text, which the key would replace.
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.utf16.count, length: 0)
        window.sendEvent(event)
    }
}

private extension NSView {
    var firstEditableTextField: NSTextField? {
        if let field = self as? NSTextField, field.isEditable { return field }
        return subviews.lazy.compactMap(\.firstEditableTextField).first
    }
}

private extension TerminalSession.Entry {
    /// The directory and the command, the output, and how the command ended, each on lines of their own.
    var attributedText: NSAttributedString {
        let text = NSMutableAttributedString()
        func append(_ string: String, _ color: BeaconColor, weight: NSFont.Weight = .regular, isHeader: Bool = false) {
            text.append(NSAttributedString(string: string, attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: weight),
                .foregroundColor: color.dynamicNSColor,
                .paragraphStyle: isHeader ? Self.headerStyle : Self.outputStyle
            ]))
        }

        append(directoryPath + " ", .muted, isHeader: true)
        append(command + "\n", .accent, weight: .medium, isHeader: true)
        if output.isTruncated {
            append("Only the end of the output is shown\n", .muted)
        }
        let outputText = output.text.trimmingCharacters(in: .newlines)
        if !outputText.isEmpty {
            append(outputText + "\n", .ink)
        }
        switch status {
        case .running: append("Running…\n", .muted)
        case .exited(code: 0): break
        case .exited(let code): append("Exit code \(code)\n", .error)
        case .stopped: append("Stopped\n", .error)
        case .failed(let message): append(message + "\n", .error)
        }
        return text
    }

    private static let headerStyle = paragraphStyle(spacingBefore: 10)
    private static let outputStyle = paragraphStyle(spacingBefore: 0)

    private static func paragraphStyle(spacingBefore: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byCharWrapping
        style.paragraphSpacingBefore = spacingBefore
        style.lineSpacing = 1
        return style
    }
}
