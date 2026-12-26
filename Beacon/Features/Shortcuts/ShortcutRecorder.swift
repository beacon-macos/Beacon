import AppKit
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    let shortcut: KeyboardShortcut
    let isRecording: Bool
    let onRecordingChange: (Bool) -> Void
    let onChange: (KeyboardShortcut) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderView {
        let view = ShortcutRecorderView()
        view.shortcut = shortcut
        view.onRecordingChange = onRecordingChange
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        view.shortcut = shortcut
        view.onRecordingChange = onRecordingChange
        view.onChange = onChange
        view.needsDisplay = true
        if isRecording, !view.isRecording {
            view.startRecording()
        }
    }
}

final class ShortcutRecorderView: NSView {
    var shortcut = KeyboardShortcut.default
    var onChange: ((KeyboardShortcut) -> Void)?
    var onRecordingChange: ((Bool) -> Void)?
    private(set) var isRecording = false {
        didSet {
            if isRecording != oldValue { onRecordingChange?(isRecording) }
        }
    }
    private var doubleModifierDetectors: [KeyboardShortcut.Modifier: DoubleModifierPressDetector] = [:]

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        startRecording()
    }

    func startRecording() {
        window?.makeFirstResponder(self)
        isRecording = true
        doubleModifierDetectors.removeAll()
        needsDisplay = true
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        doubleModifierDetectors.removeAll()
        needsDisplay = true
        return super.resignFirstResponder()
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else {
            super.flagsChanged(with: event)
            return
        }
        if let modifier = doubleTappedModifier(in: event) {
            finishRecording(with: .doubleTap(modifier))
        }
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == KeyCode.escape {
            cancelRecording()
            return
        }

        doubleModifierDetectors.removeAll()
        let newShortcut = KeyboardShortcut(event: event)
        guard newShortcut.modifiers != 0 else {
            NSSound.beep()
            return
        }
        finishRecording(with: newShortcut)
    }

    private func doubleTappedModifier(in event: NSEvent) -> KeyboardShortcut.Modifier? {
        let pressedModifiers = event.modifierFlags.intersection([.command, .option, .control, .shift, .function])
        var doubleTappedModifier: KeyboardShortcut.Modifier?
        // Every detector must see every change, so this does not stop at the first match.
        for modifier in KeyboardShortcut.Modifier.allCases {
            let isDoubleTap = doubleModifierDetectors[modifier, default: DoubleModifierPressDetector()].flagsChanged(
                modifierIsPressed: pressedModifiers.contains(modifier.eventFlag),
                hasOtherModifiers: !pressedModifiers.subtracting(modifier.eventFlag).isEmpty,
                timestamp: event.timestamp
            )
            if isDoubleTap {
                doubleTappedModifier = modifier
            }
        }
        return doubleTappedModifier
    }

    private func finishRecording(with newShortcut: KeyboardShortcut) {
        shortcut = newShortcut
        isRecording = false
        onChange?(newShortcut)
        window?.makeFirstResponder(nil)
        needsDisplay = true
    }

    private func cancelRecording() {
        isRecording = false
        window?.makeFirstResponder(nil)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawBackground()

        let title = title
        let height = title.size().height
        title.draw(in: NSRect(x: 8, y: (bounds.height - height) / 2, width: bounds.width - 16, height: height))
    }

    private func drawBackground() {
        let fillColor = isRecording ? BeaconColor.selection : BeaconColor.canvas
        fillColor.dynamicNSColor.setFill()
        bounds.fill()

        let strokeColor = isRecording ? BeaconColor.accent : BeaconColor.border
        strokeColor.dynamicNSColor.setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()
    }

    private var title: NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let title = NSMutableAttributedString(
            string: isRecording ? "Type shortcut…" : shortcut.displayName,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: (isRecording ? BeaconColor.muted : BeaconColor.ink).dynamicNSColor,
                .paragraphStyle: style
            ]
        )
        if !isRecording {
            // Kerning separates the keys, because a space of any kind is a full character wide in a monospaced font.
            let modifiersLength = shortcut.keyCapComponents.dropLast().joined().utf16.count
            title.addAttribute(.kern, value: 3, range: NSRange(location: 0, length: modifiersLength))
        }
        return title
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
