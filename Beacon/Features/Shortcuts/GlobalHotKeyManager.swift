import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Registers the shortcut that opens Beacon from any application.
@MainActor
final class GlobalHotKeyManager {
    var onPressed: (() -> Void)?

    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var modifierPollTimer: Timer?
    private var previousKeyDownEventCount: UInt32 = 0
    private var doubleModifierDetector = DoubleModifierPressDetector()
    private var monitoredDoubleModifier: KeyboardShortcut.DoubleTapModifier?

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

    /// Returns a human-readable error when macOS refuses the shortcut.
    func register(shortcut: KeyboardShortcut) -> String? {
        removeShortcutRegistration()

        if let modifier = shortcut.doubleTapModifier {
            return registerDoubleModifier(modifier)
        }

        let signature = OSType(0x42434E31) // "BCN1"
        let identifier = EventHotKeyID(signature: signature, id: 1)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )

        guard status == noErr else {
            return "That shortcut is already used by macOS or another app."
        }
        return nil
    }

    private func registerDoubleModifier(_ modifier: KeyboardShortcut.DoubleTapModifier) -> String? {
        monitoredDoubleModifier = modifier
        previousKeyDownEventCount = CGEventSource.counterForEventType(
            .combinedSessionState,
            eventType: .keyDown
        )

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollModifierState()
            }
        }
        modifierPollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        return nil
    }

    private func pollModifierState() {
        let keyDownEventCount = CGEventSource.counterForEventType(
            .combinedSessionState,
            eventType: .keyDown
        )
        if keyDownEventCount != previousKeyDownEventCount {
            doubleModifierDetector.reset()
            previousKeyDownEventCount = keyDownEventCount
        }
        guard let modifier = monitoredDoubleModifier else { return }

        let flags = CGEventSource.flagsState(.combinedSessionState)
        let relevantFlags: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn]
        let deviceFlags = flags.intersection(relevantFlags)
        var otherModifiers = deviceFlags
        otherModifiers.remove(modifier.cgEventFlag)
        let triggered = doubleModifierDetector.flagsChanged(
            modifierIsPressed: deviceFlags.contains(modifier.cgEventFlag),
            hasOtherModifiers: !otherModifiers.isEmpty,
            timestamp: ProcessInfo.processInfo.systemUptime
        )
        if triggered { onPressed?() }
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
