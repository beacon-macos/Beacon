import Foundation
import Observation

@MainActor
@Observable
final class ShortcutSettings {
    var shortcut: KeyboardShortcut {
        didSet {
            save()
            onChange?(shortcut)
        }
    }

    var registrationError: String?

    @ObservationIgnored var onChange: ((KeyboardShortcut) -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        shortcut = Self.savedShortcut(in: defaults) ?? .default
    }

    private func save() {
        defaults.set(shortcut.kind.rawValue, forKey: Keys.kind)
        defaults.set(Int(shortcut.keyCode), forKey: Keys.keyCode)
        defaults.set(Int(shortcut.modifiers), forKey: Keys.modifiers)
    }

    private static func savedShortcut(in defaults: UserDefaults) -> KeyboardShortcut? {
        guard defaults.object(forKey: Keys.keyCode) != nil else { return nil }
        return KeyboardShortcut(
            kind: KeyboardShortcut.Kind(rawValue: defaults.integer(forKey: Keys.kind)) ?? .keyCombination,
            keyCode: UInt32(defaults.integer(forKey: Keys.keyCode)),
            modifiers: UInt32(defaults.integer(forKey: Keys.modifiers))
        )
    }

    private enum Keys {
        static let kind = "launcherShortcutKind"
        static let keyCode = "launcherShortcutKeyCode"
        static let modifiers = "launcherShortcutModifiers"
    }
}
