import AppKit
import SwiftUI
import Testing
@testable import Beacon

/// Sends events straight to windows that are never shown, so the tests do not take over the screen.
@MainActor
struct SettingsWindowTests {
    private static let escape: UInt16 = 53

    @Test func escapeClosesSettings() throws {
        try withSettingsWindow { window in
            let escape = try keyDown("\u{1b}", keyCode: Self.escape)
            let didClose = closes(window) { window.sendEvent(escape) }
            #expect(didClose)
        }
    }

    @Test func commandWClosesSettings() throws {
        try withSettingsWindow { window in
            let commandW = try keyDown("w", keyCode: 13, modifiers: .command)
            let didClose = closes(window) { _ = window.performKeyEquivalent(with: commandW) }
            #expect(didClose)
        }
    }

    @Test func otherShortcutsKeepSettingsOpen() throws {
        try withSettingsWindow { window in
            let optionCommandW = try keyDown("w", keyCode: 13, modifiers: [.command, .option])
            let didClose = closes(window) { _ = window.performKeyEquivalent(with: optionCommandW) }
            #expect(!didClose)
        }
    }

    @Test func closeButtonActionClosesSettings() throws {
        try withSettingsWindow { window in
            let content = try #require(window.contentViewController as? NSHostingController<SettingsView>)
            let didClose = closes(window) { content.rootView.onClose() }
            #expect(didClose)
        }
    }

    @Test func settingsHaveNoSystemTitleBar() throws {
        try withSettingsWindow { window in
            #expect(!window.styleMask.contains(.titled))
            #expect(window.canBecomeKey)
        }
    }

    @Test func escapeCancelsRecordingBeforeClosingSettings() throws {
        try withSettingsWindow { window in
            let recorder = try #require(findRecorder(in: window.contentView))
            let escape = try keyDown("\u{1b}", keyCode: Self.escape)
            recorder.mouseDown(with: try mouse(.leftMouseDown, at: .zero, in: window))
            #expect(recorder.isRecording)

            let closedWhileRecording = closes(window) { window.sendEvent(escape) }
            #expect(!closedWhileRecording)
            #expect(!recorder.isRecording)

            let closedAfterwards = closes(window) { window.sendEvent(escape) }
            #expect(closedAfterwards)
        }
    }

    @Test func recorderChangesTheShortcutOnlyWhileRecording() throws {
        try withSettingsWindow { window in
            let recorder = try #require(findRecorder(in: window.contentView))
            var recorded: [Beacon.KeyboardShortcut] = []
            recorder.onChange = { recorded.append($0) }
            let keys = try keyDown("j", keyCode: 38, modifiers: [.command, .shift])

            recorder.keyDown(with: keys)
            #expect(recorded.isEmpty)

            recorder.mouseDown(with: try mouse(.leftMouseDown, at: .zero, in: window))
            recorder.keyDown(with: keys)
            #expect(recorded == [Beacon.KeyboardShortcut(event: keys)])
            #expect(!recorder.isRecording)
        }
    }

    private func withSettingsWindow(_ body: (NSWindow) throws -> Void) throws {
        let suiteName = "BeaconTests.SettingsWindow.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = SettingsWindowController(model: LauncherModel(defaults: defaults))
        let window = try #require(controller.window)
        window.layoutIfNeeded()
        try body(window)
    }

    private func closes(_ window: NSWindow, _ action: () -> Void) -> Bool {
        var didClose = false
        let observer = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: nil
        ) { _ in
            MainActor.assumeIsolated { didClose = true }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        action()
        return didClose
    }

    private func findRecorder(in view: NSView?) -> ShortcutRecorderView? {
        guard let view else { return nil }
        if let recorder = view as? ShortcutRecorderView { return recorder }
        return view.subviews.lazy.compactMap { findRecorder(in: $0) }.first
    }

    private func keyDown(
        _ characters: String,
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        ))
    }

    private func mouse(_ type: NSEvent.EventType, at location: NSPoint, in window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseDown ? 1 : 0
        ))
    }
}
