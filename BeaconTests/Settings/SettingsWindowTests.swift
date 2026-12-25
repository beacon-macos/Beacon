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

    @Test func settingsFloatLikeTheLauncherWithoutActivatingBeacon() throws {
        try withSettingsWindow { window in
            let panel = try #require(window as? FloatingPanel)
            #expect(panel.styleMask.contains(.nonactivatingPanel))
            #expect(panel.level == .floating)
            #expect(!panel.hidesOnDeactivate)
        }
    }

    @Test func settingsStartOverAfterLosingTheFocus() throws {
        let controller = try makeController(named: #function)
        let window = try #require(controller.window)
        let model = try #require(window.contentViewController as? NSHostingController<SettingsView>).rootView.model
        var hideCount = 0
        controller.onHide = { hideCount += 1 }
        model.open(.clipboard)
        model.moveSelection(by: 1)

        let didClose = closes(window) { loseFocus(window) }
        #expect(didClose)
        #expect(hideCount == 1)

        controller.openPage(ofExtension: nil)
        #expect(model.tab == .general)
        #expect(model.selectedControl == nil)
    }

    @Test func losingTheFocusStopsRecording() throws {
        try withSettingsWindow { window in
            let recorder = try #require(findRecorder(in: window.contentView))
            recorder.mouseDown(with: try mouse(.leftMouseDown, at: .zero, in: window))
            #expect(recorder.isRecording)

            loseFocus(window)
            #expect(!recorder.isRecording)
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

    @Test func commandDigitOpensATab() throws {
        try withSettingsWindow { window in
            let content = try #require(window.contentViewController as? NSHostingController<SettingsView>)
            let commandFour = try keyDown("4", keyCode: 21, modifiers: .command)
            #expect(window.performKeyEquivalent(with: commandFour))
            #expect(content.rootView.model.tab == .updates)
        }
    }

    @Test func returnOnTheShortcutRecordsTheNextKeys() async throws {
        let controller = try makeController(named: #function)
        let window = try #require(controller.window)
        let model = try #require(window.contentViewController as? NSHostingController<SettingsView>).rootView.model
        let recorder = try #require(findRecorder(in: window.contentView))
        let down = try keyDown("\u{F701}", keyCode: 125)
        window.sendEvent(down)
        window.sendEvent(down)
        window.sendEvent(try keyDown("\r", keyCode: 36))
        try await waitUntil {
            window.layoutIfNeeded()
            return recorder.isRecording
        }

        let commandTwo = try keyDown("2", keyCode: 19, modifiers: .command)
        window.sendEvent(commandTwo)
        #expect(model.shortcuts.shortcut == Beacon.KeyboardShortcut(event: commandTwo))
        #expect(model.tab == .general)
        #expect(!model.isRecordingShortcut)

        window.sendEvent(commandTwo)
        #expect(model.tab == .extensions)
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

    private func withSettingsWindow(named name: String = #function, _ body: (NSWindow) throws -> Void) throws {
        try body(try #require(makeController(named: name).window))
    }

    private func makeController(named name: String) throws -> SettingsWindowController {
        let dependencies = AppDependencies(
            defaults: isolatedDefaults(named: name),
            clipboardDirectory: try temporaryDirectory(),
            clipboardKeychain: InMemoryClipboardKeychain(),
            loginService: LoginServiceStub()
        )
        let controller = SettingsWindowController { onClose in
            SettingsView(dependencies: dependencies, onClose: onClose)
        }
        controller.window?.layoutIfNeeded()
        return controller
    }

    private func loseFocus(_ window: NSWindow) {
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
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
