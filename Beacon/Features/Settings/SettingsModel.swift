import Observation
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case extensions
    case clipboard
    case updates
    case keyboard

    var id: Self { self }
}

enum SettingsControl: Hashable {
    case theme
    case shortcut
    case resetShortcut
    case openAtLogin
    case manageExtensions
    case extensionSettings(id: String)
    case liveCommandTrigger
    case extensionSetting(id: String)
    case saveExtensionSetting(id: String)
    case removeExtensionSetting(id: String)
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
    let extensions: ExtensionManager
    let updater: Updater
    let loginItem: LoginItem

    private(set) var tab = SettingsTab.general
    private(set) var selectedControl: SettingsControl?
    private(set) var isRecordingShortcut = false
    /// What the person typed by setting. Saved values stay hidden, because anyone who sees them can use them.
    private(set) var typedValues: [String: String] = [:]
    private(set) var settingErrors: [String: String] = [:]
    private var openExtensionID: String?

    @ObservationIgnored private let onManageExtensions: () -> Void
    @ObservationIgnored private let onInstallUpdate: () -> Void

    init(
        appearance: AppearanceSettings,
        shortcuts: ShortcutSettings,
        clipboardHistory: ClipboardHistory,
        extensions: ExtensionManager,
        updater: Updater,
        loginItem: LoginItem,
        onManageExtensions: @escaping () -> Void,
        onInstallUpdate: @escaping () -> Void
    ) {
        self.appearance = appearance
        self.shortcuts = shortcuts
        self.clipboardHistory = clipboardHistory
        self.extensions = extensions
        self.updater = updater
        self.loginItem = loginItem
        self.onManageExtensions = onManageExtensions
        self.onInstallUpdate = onInstallUpdate
    }

    var scheme: ColorScheme {
        appearance.colorScheme
    }

    // MARK: - Navigation

    var controls: [SettingsControl] {
        switch tab {
        case .general: [.theme, .shortcut, .resetShortcut, .openAtLogin]
        case .extensions where openExtension != nil: openExtension.map(controls) ?? []
        case .extensions: [.manageExtensions] + extensionsWithSettings.map { .extensionSettings(id: $0.id) }
        case .clipboard: [.clipboardHistory, .clearClipboardHistory]
        case .updates: [.automaticUpdates, .update]
        case .keyboard: []
        }
    }

    private func controls(of installedExtension: InstalledExtension) -> [SettingsControl] {
        (installedExtension.hasLiveCommands ? [.liveCommandTrigger] : []) + installedExtension.settings.flatMap { setting in
            [
                .removeExtensionSetting(id: setting.id),
                .extensionSetting(id: setting.id),
                .saveExtensionSetting(id: setting.id)
            ]
        }
    }

    var extensionsWithSettings: [InstalledExtension] {
        extensions.installed.filter(\.hasSettingsPage)
    }

    /// The extension whose settings are shown instead of the list of extensions.
    var openExtension: InstalledExtension? {
        extensionsWithSettings.first { $0.id == openExtensionID }
    }

    func open(_ tab: SettingsTab) {
        self.tab = tab
        selectedControl = nil
        isRecordingShortcut = false
        openExtensionID = nil
        typedValues = [:]
        settingErrors = [:]
        loginItem.refresh()
    }

    func openSettings(ofExtension id: String) {
        open(.extensions)
        openExtensionID = id
        selectedControl = firstEmptySetting.map { .extensionSetting(id: $0.id) } ?? openExtension.flatMap { controls(of: $0).first }
    }

    /// Returns `false` when there is nothing to go back to.
    func goBack() -> Bool {
        guard let id = openExtension?.id else { return false }
        open(.extensions)
        selectedControl = .extensionSettings(id: id)
        return true
    }

    func moveTab(by offset: Int) {
        let tabs = SettingsTab.allCases
        let index = tabs.firstIndex(of: tab)! + offset
        open(tabs[(index + tabs.count) % tabs.count])
    }

    func moveSelection(by offset: Int) {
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

    func select(_ control: SettingsControl?) {
        selectedControl = control
    }

    // MARK: - Controls

    func isEnabled(_ control: SettingsControl) -> Bool {
        switch control {
        case .resetShortcut: shortcuts.shortcut != .default
        case .clearClipboardHistory: !clipboardHistory.entries.isEmpty
        case .saveExtensionSetting(let id): !typedValue(of: id).isEmpty
        case .removeExtensionSetting(let id): savedValue(of: id) != nil
        case .update: !updater.isBusy
        case .theme, .shortcut, .openAtLogin, .manageExtensions, .extensionSettings, .liveCommandTrigger,
             .extensionSetting, .clipboardHistory, .automaticUpdates: true
        }
    }

    func activateSelectedControl() {
        guard let selectedControl else { return }
        activate(selectedControl)
        // Buttons such as the one that resets the shortcut disable themselves.
        if self.selectedControl == selectedControl, !isEnabled(selectedControl) {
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
        case .openAtLogin: loginItem.setEnabled(!loginItem.isEnabled)
        case .manageExtensions: onManageExtensions()
        case .extensionSettings(let id): openSettings(ofExtension: id)
        case .liveCommandTrigger:
            let triggers = LiveCommandTrigger.allCases
            let index = triggers.firstIndex(of: liveCommandTrigger)!
            select(triggers[(index + 1) % triggers.count])
        case .extensionSetting(let id), .saveExtensionSetting(let id): saveTypedValue(of: id)
        case .removeExtensionSetting(let id): setValue(nil, of: id)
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

// MARK: - Settings of an extension

extension SettingsModel {
    var liveCommandTrigger: LiveCommandTrigger {
        openExtension.map { extensions.settings.trigger(ofExtension: $0.id) } ?? .pause
    }

    func select(_ trigger: LiveCommandTrigger) {
        setValue(trigger.rawValue, of: ExtensionSettings.triggerID)
    }

    func moveLiveCommandTrigger(by offset: Int) {
        let triggers = LiveCommandTrigger.allCases
        let index = triggers.firstIndex(of: liveCommandTrigger)! + offset
        guard triggers.indices.contains(index) else { return }
        select(triggers[index])
    }

    func savedValue(of settingID: String) -> String? {
        openExtension.flatMap { extensions.settings.values(for: $0)[settingID] }
    }

    func typedValue(of settingID: String) -> String {
        typedValues[settingID] ?? ""
    }

    func type(_ text: String, of settingID: String) {
        // The field writes its text back when it gains or loses the focus.
        guard text != typedValue(of: settingID) else { return }
        typedValues[settingID] = text
        settingErrors[settingID] = nil
    }

    private var firstEmptySetting: ExtensionManifest.Setting? {
        openExtension?.settings.first { savedValue(of: $0.id) == nil }
    }

    /// Continues with the next setting that needs a value.
    private func saveTypedValue(of settingID: String) {
        guard !typedValue(of: settingID).isEmpty,
              let setting = openExtension?.settings.first(where: { $0.id == settingID }) else { return }
        guard let value = ExtensionSettings.value(from: typedValue(of: settingID), for: setting.type) else {
            settingErrors[settingID] = switch setting.type {
            case .url: "Enter a full address that starts with https://."
            case .secret: "Use up to 512 Latin letters, digits, and symbols."
            }
            return
        }
        setValue(value, of: settingID)
        if settingErrors[settingID] == nil, let firstEmptySetting {
            selectedControl = .extensionSetting(id: firstEmptySetting.id)
        }
    }

    private func setValue(_ value: String?, of settingID: String) {
        guard let openExtension else { return }
        do {
            try extensions.settings.setValue(value, of: settingID, ofExtension: openExtension.id)
            typedValues[settingID] = nil
            settingErrors[settingID] = nil
        } catch {
            settingErrors[settingID] = "Couldn’t save the change. \(error.localizedDescription)"
        }
    }
}
