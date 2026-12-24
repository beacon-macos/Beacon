import Foundation

/// Recognizes two quick presses of the same modifier key.
struct DoubleModifierPressDetector {
    static let maximumInterval: TimeInterval = 0.4

    private var isModifierPressed = false
    private var previousPressTimestamp: TimeInterval?

    mutating func flagsChanged(
        modifierIsPressed: Bool,
        hasOtherModifiers: Bool,
        timestamp: TimeInterval
    ) -> Bool {
        if hasOtherModifiers {
            reset()
            isModifierPressed = modifierIsPressed
            return false
        }

        guard modifierIsPressed != isModifierPressed else { return false }
        isModifierPressed = modifierIsPressed
        guard modifierIsPressed else { return false }

        if let previousPressTimestamp,
           timestamp >= previousPressTimestamp,
           timestamp - previousPressTimestamp <= Self.maximumInterval {
            self.previousPressTimestamp = nil
            return true
        }

        previousPressTimestamp = timestamp
        return false
    }

    mutating func reset() {
        isModifierPressed = false
        previousPressTimestamp = nil
    }
}
