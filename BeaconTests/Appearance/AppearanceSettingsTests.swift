import SwiftUI
import Testing
@testable import Beacon

@MainActor
struct AppearanceSettingsTests {
    @Test func chosenThemeIsAppliedAndRestored() {
        let defaults = isolatedDefaults(named: #function)
        let appearance = AppearanceSettings(defaults: defaults)
        #expect(appearance.theme == .system)

        appearance.theme = .dark
        #expect(appearance.colorScheme == .dark)
        appearance.theme = .light
        #expect(appearance.colorScheme == .light)

        #expect(AppearanceSettings(defaults: defaults).theme == .light)
    }
}
