import Observation
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case extensions
    case clipboard
    case updates
    case keyboard

    var id: Self { self }

    var controls: [SettingsControl] {
        switch self {
        case .general: [.theme, .shortcut, .resetShortcut]
        case .extensions: [.manageExtensions]
        case .clipboard: [.clipboardHistory, .clearClipboardHistory]
        case .updates: [.automaticUpdates, .update]
        case .keyboard: []
        }
    }
}

enum SettingsControl {
    case theme
    case shortcut
    case resetShortcut
    case manageExtensions
    case clipboardHistory
    case clearClipboardHistory
    case automaticUpdates
    case update
}

@MainActor
@Observable
final class SettingsModel {
    let appearance: AppearanceSettings
    let shortcuts: ShortcutSettings
    let clipboardHistory: ClipboardHistory
    let updater: Updater

    private(set) var tab = SettingsTab.general
    private(set) var selectedControl: SettingsControl?
    private(set) var isRecordingShortcut = false

    @ObservationIgnored private let onManageExtensions: () -> Void
    @ObservationIgnored private let onInstallUpdate: () -> Void

    init(
        appearance: AppearanceSettings,
        shortcuts: ShortcutSettings,
        clipboardHistory: ClipboardHistory,
        updater: Updater,
        onManageExtensions: @escaping () -> Void,
        onInstallUpdate: @escaping () -> Void
    ) {
        self.appearance = appearance
        self.shortcuts = shortcuts
        self.clipboardHistory = clipboardHistory
        self.updater = updater
        self.onManageExtensions = onManageExtensions
        self.onInstallUpdate = onInstallUpdate
    }

    var scheme: ColorScheme {
        appearance.colorScheme
    }

    // MARK: - Navigation

    func open(_ tab: SettingsTab) {
        self.tab = tab
        selectedControl = nil
        isRecordingShortcut = false
    }

    func moveTab(by offset: Int) {
        let tabs = SettingsTab.allCases
        let index = tabs.firstIndex(of: tab)! + offset
        open(tabs[(index + tabs.count) % tabs.count])
    }

    func moveSelection(by offset: Int) {
        let controls = tab.controls
        var index = (selectedControl.flatMap(controls.firstIndex) ?? -1) + offset
        while controls.indices.contains(index), !isEnabled(controls[index]) {
            index += offset
        }
        if controls.indices.contains(index) {
            selectedControl = controls[index]
        } else if index < 0 {
            selectedControl = nil
        }
    }

    func clearSelection() {
        selectedControl = nil
    }

    // MARK: - Controls

    func isEnabled(_ control: SettingsControl) -> Bool {
        switch control {
        case .resetShortcut: shortcuts.shortcut != .default
        case .clearClipboardHistory: !clipboardHistory.entries.isEmpty
        case .update: !updater.isBusy
        case .theme, .shortcut, .manageExtensions, .clipboardHistory, .automaticUpdates: true
        }
    }

    func activateSelectedControl() {
        guard let selectedControl else { return }
        activate(selectedControl)
        // Resetting and clearing disable their own button.
        if [.resetShortcut, .clearClipboardHistory].contains(selectedControl), !isEnabled(selectedControl) {
            moveSelection(by: -1)
        }
    }

    func activate(_ control: SettingsControl) {
        guard isEnabled(control) else { return }
        switch control {
        case .theme:
            let themes = AppTheme.allCases
            let index = themes.firstIndex(of: appearance.theme)!
            select(themes[(index + 1) % themes.count])
        case .shortcut: isRecordingShortcut = true
        case .resetShortcut: shortcuts.shortcut = .default
        case .manageExtensions: onManageExtensions()
        case .clipboardHistory: clipboardHistory.isEnabled.toggle()
        case .clearClipboardHistory: clipboardHistory.clear()
        case .automaticUpdates: updater.automaticallyInstallsUpdates.toggle()
        case .update:
            if updater.release != nil {
                onInstallUpdate()
            } else {
                Task { await updater.checkForUpdates() }
            }
        }
    }

    func select(_ theme: AppTheme) {
        withAnimation(.easeInOut(duration: 0.25)) {
            appearance.theme = theme
        }
    }

    func moveTheme(by offset: Int) {
        let themes = AppTheme.allCases
        let index = themes.firstIndex(of: appearance.theme)! + offset
        guard themes.indices.contains(index) else { return }
        select(themes[index])
    }

    func shortcutRecordingChanged(to isRecording: Bool) {
        guard isRecordingShortcut != isRecording else { return }
        isRecordingShortcut = isRecording
    }
}
