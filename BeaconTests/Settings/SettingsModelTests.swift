import AppKit
import Foundation
import ServiceManagement
import Testing
@testable import Beacon

@MainActor
struct SettingsModelTests {
    @Test func arrowsMoveThroughTheTabsAndAround() throws {
        let model = try makeModel()
        #expect(model.tab == .general)

        press(.right, in: model)
        #expect(model.tab == .extensions)
        press(.left, in: model)
        press(.left, in: model)
        #expect(model.tab == .keyboard)
        press(.right, in: model)
        #expect(model.tab == .general)
    }

    @Test func commandDigitsAndControlTabSwitchTabsFromAControl() throws {
        let model = try makeModel()
        press(.down, in: model)
        #expect(model.selectedControl == .theme)

        #expect(press(.four, modifiers: .command, in: model))
        #expect(model.tab == .updates)
        #expect(model.selectedControl == nil)

        press(.down, in: model)
        press(.tab, modifiers: .control, in: model)
        #expect(model.tab == .keyboard)
        #expect(model.selectedControl == nil)
        press(.tab, modifiers: [.control, .shift], in: model)
        #expect(model.tab == .updates)
    }

    @Test func otherKeysAreLeftToMacOS() throws {
        let model = try makeModel()
        #expect(!press(.tab, in: model))
        #expect(!press(.space, in: model))
        #expect(!press(.six, modifiers: .command, in: model))
        #expect(!press(.right, modifiers: .command, in: model))
        #expect(model.tab == .general)
    }

    @Test func upAndDownSkipDisabledControlsAndReturnToTheTabs() throws {
        let model = try makeModel()
        press(.down, in: model)
        press(.down, in: model)
        #expect(model.selectedControl == .shortcut)
        press(.down, in: model)
        #expect(model.selectedControl == .openAtLogin)
        press(.down, in: model)
        #expect(model.selectedControl == .openAtLogin)

        model.shortcuts.shortcut = .doubleTap(.command)
        press(.up, in: model)
        #expect(model.selectedControl == .resetShortcut)

        press(.up, in: model)
        press(.up, in: model)
        press(.up, in: model)
        #expect(model.selectedControl == nil)
    }

    @Test func theKeyboardTabHasNothingToSelect() throws {
        let model = try makeModel()
        model.open(.keyboard)
        press(.down, in: model)
        #expect(model.selectedControl == nil)
    }

    @Test func arrowsChooseTheThemeWithoutLeavingTheTab() throws {
        let model = try makeModel()
        press(.down, in: model)
        press(.left, in: model)
        #expect(model.appearance.theme == .system)
        press(.right, in: model)
        press(.right, in: model)
        press(.right, in: model)
        #expect(model.appearance.theme == .dark)
        #expect(model.tab == .general)
        press(.return, in: model)
        #expect(model.appearance.theme == .system)
    }

    @Test func onlyAFreshReturnTurnsASwitchOff() throws {
        let model = try makeModel()
        model.open(.clipboard)
        press(.down, in: model)

        press(.left, in: model)
        press(.return, isRepeat: true, in: model)
        #expect(model.clipboardHistory.isEnabled)
        press(.return, in: model)
        #expect(!model.clipboardHistory.isEnabled)
    }

    @Test func resettingTheShortcutMovesTheSelectionOffTheDisabledButton() throws {
        let model = try makeModel()
        model.shortcuts.shortcut = .doubleTap(.command)
        for _ in 0..<3 { press(.down, in: model) }
        press(.return, in: model)
        #expect(model.shortcuts.shortcut == .default)
        #expect(model.selectedControl == .shortcut)
    }

    @Test func returnChangesWhetherBeaconOpensAtLogin() throws {
        let service = LoginServiceStub()
        let model = try SettingsModel(defaults: isolatedDefaults(named: #function), loginService: service)
        model.select(.openAtLogin)
        press(.return, in: model)
        #expect(service.status == .enabled)
        press(.return, in: model)
        #expect(service.status == .notRegistered)
    }

    @Test func openingATabShowsWhatWasChangedInSystemSettings() throws {
        let service = LoginServiceStub()
        let model = try SettingsModel(defaults: isolatedDefaults(named: #function), loginService: service)
        service.status = .enabled
        model.open(.general)
        #expect(model.loginItem.isEnabled)
    }

    @Test func returnOpensTheExtensions() throws {
        var openCount = 0
        let model = try makeModel { openCount += 1 }
        model.open(.extensions)
        press(.return, in: model)
        #expect(openCount == 0)
        press(.down, in: model)
        press(.return, in: model)
        #expect(openCount == 1)
    }

    @Test func horizontalArrowsStayInATextField() throws {
        let model = try makeModel()
        #expect(!press(.right, isEditingText: true, in: model))
        #expect(model.tab == .general)
        #expect(press(.down, isEditingText: true, in: model))
        #expect(model.selectedControl == .theme)
    }

    private enum Key: UInt16 {
        case `return` = 36
        case tab = 48
        case space = 49
        case four = 21
        case six = 22
        case left = 123
        case right = 124
        case down = 125
        case up = 126
    }

    @discardableResult
    private func press(
        _ key: Key,
        modifiers: NSEvent.ModifierFlags = [],
        isRepeat: Bool = false,
        isEditingText: Bool = false,
        in model: SettingsModel
    ) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            // macOS marks the arrow keys with these flags.
            modifierFlags: key.rawValue >= Key.left.rawValue ? modifiers.union([.numericPad, .function]) : modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "",
            charactersIgnoringModifiers: "",
            isARepeat: isRepeat,
            keyCode: key.rawValue
        )!
        return model.handleKeyDown(event, isEditingText: isEditingText)
    }

    private func makeModel(
        named name: String = #function,
        onManageExtensions: @escaping () -> Void = {}
    ) throws -> SettingsModel {
        try SettingsModel(defaults: isolatedDefaults(named: name), onManageExtensions: onManageExtensions)
    }
}
