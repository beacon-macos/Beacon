import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class AppearanceSettings {
    var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Self.themeKey) }
    }

    var colorScheme: ColorScheme {
        theme.colorScheme ?? systemColorScheme
    }

    private static let themeKey = "launcherTheme"

    private var systemColorScheme: ColorScheme
    private var systemAppearanceObservation: NSKeyValueObservation?
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        theme = (defaults.object(forKey: Self.themeKey) as? Int).flatMap(AppTheme.init) ?? .system
        systemColorScheme = Self.colorScheme(for: NSApplication.shared.effectiveAppearance)
        observeSystemAppearance()
    }

    private func observeSystemAppearance() {
        systemAppearanceObservation = NSApplication.shared.observe(
            \.effectiveAppearance,
            options: [.new]
        ) { [weak self] _, change in
            guard let appearance = change.newValue else { return }
            let scheme = Self.colorScheme(for: appearance)
            Task { @MainActor [weak self] in
                self?.systemColorScheme = scheme
            }
        }
    }

    nonisolated private static func colorScheme(for appearance: NSAppearance) -> ColorScheme {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }
}
