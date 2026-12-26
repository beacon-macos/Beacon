import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation

@MainActor
final class GlobalHotKeyManager {
    private static let hotKeyID = EventHotKeyID(signature: OSType(0x42434E31), id: 1) // "BCN1"
    private static let modifierPollInterval: TimeInterval = 1.0 / 60.0

    var onPressed: (() -> Void)?

    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var modifierPollTimer: Timer?
    private var previousKeyDownEventCount: UInt32 = 0
    private var doubleModifierDetector = DoubleModifierPressDetector()
    private var monitoredDoubleModifier: KeyboardShortcut.Modifier?

    init() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(context).takeUnretainedValue()
                manager.onPressed?()
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        modifierPollTimer?.invalidate()
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    func register(shortcut: KeyboardShortcut) -> String? {
        removeShortcutRegistration()

        if let modifier = shortcut.doubleTapModifier {
            startMonitoringDoubleTap(of: modifier)
            return nil
        }

        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            Self.hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )

        return status == noErr ? nil : "That shortcut is already used by macOS or another app."
    }

    private func startMonitoringDoubleTap(of modifier: KeyboardShortcut.Modifier) {
        monitoredDoubleModifier = modifier
        previousKeyDownEventCount = Self.keyDownEventCount

        let timer = Timer(timeInterval: Self.modifierPollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollModifierState()
            }
        }
        modifierPollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func pollModifierState() {
        let keyDownEventCount = Self.keyDownEventCount
        if keyDownEventCount != previousKeyDownEventCount {
            doubleModifierDetector.reset()
            previousKeyDownEventCount = keyDownEventCount
        }
        guard let modifier = monitoredDoubleModifier else { return }

        let pressedModifiers = CGEventSource.flagsState(.combinedSessionState)
            .intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn])
        let isDoubleTap = doubleModifierDetector.flagsChanged(
            modifierIsPressed: pressedModifiers.contains(modifier.cgEventFlag),
            hasOtherModifiers: !pressedModifiers.subtracting(modifier.cgEventFlag).isEmpty,
            timestamp: ProcessInfo.processInfo.systemUptime
        )
        if isDoubleTap { onPressed?() }
    }

    private static var keyDownEventCount: UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)
    }

    private func removeShortcutRegistration() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        modifierPollTimer?.invalidate()
        modifierPollTimer = nil
        monitoredDoubleModifier = nil
        doubleModifierDetector.reset()
    }
}
