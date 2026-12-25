import AppKit
import ApplicationServices

/// Pastes the clipboard into the field that has the insertion point in the frontmost application.
///
/// macOS lets Beacon press keys in other applications only after the person allows it under Accessibility.
@MainActor
enum FocusedField {
    private static let pasteKeyCode: CGKeyCode = 9
    /// The launcher gives the keyboard back only shortly after it closes.
    private static let focusDelay = Duration.milliseconds(120)
    private static var hasAskedForAccess = false

    static func paste() {
        guard AXIsProcessTrusted() else {
            askForAccess()
            return
        }
        Task {
            try? await Task.sleep(for: focusDelay)
            guard let application = NSWorkspace.shared.frontmostApplication,
                  application.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                  mightAcceptText(focusedElementOf: application) else { return }
            pressPaste()
        }
    }

    /// Asks once until Beacon is opened again, because the text is on the clipboard either way.
    private static func askForAccess() {
        guard !hasAskedForAccess else { return }
        hasAskedForAccess = true
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
    }

    private static func mightAcceptText(focusedElementOf application: NSRunningApplication) -> Bool {
        let element = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard let focused = attribute(kAXFocusedUIElementAttribute, of: element),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return true }

        let focusedElement = focused as! AXUIElement
        var isSettable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(focusedElement, kAXSelectedTextRangeAttribute as CFString, &isSettable)
        return isSettable.boolValue || mightAcceptText(role: attribute(kAXRoleAttribute, of: focusedElement) as? String)
    }

    /// Browsers and applications built on them often report only the page or a group around the field.
    static func mightAcceptText(role: String?) -> Bool {
        guard let role else { return true }
        return [
            kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXGroupRole, kAXUnknownRole, "AXWebArea"
        ].contains(role)
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func pressPaste() {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isKeyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: pasteKeyCode, keyDown: isKeyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
