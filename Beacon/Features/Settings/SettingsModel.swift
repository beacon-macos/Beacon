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
    case manageExtensions
    case extensionSettings(id: String)
    case address(settingID: String)
    case saveAddress(settingID: String)
    case removeAddress(settingID: String)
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

    private(set) var tab = SettingsTab.general
    private(set) var selectedControl: SettingsControl?
    private(set) var isRecordingShortcut = false
    /// The typed addresses by setting. The saved ones stay hidden, because anyone who sees them can use them.
    private(set) var typedAddresses: [String: String] = [:]
    private(set) var addressErrors: [String: String] = [:]
    private var openExtensionID: String?

    @ObservationIgnored private let onManageExtensions: () -> Void
    @ObservationIgnored private let onInstallUpdate: () -> Void

    init(
        appearance: AppearanceSettings,
        shortcuts: ShortcutSettings,
        clipboardHistory: ClipboardHistory,
        extensions: ExtensionManager,
        updater: Updater,
        onManageExtensions: @escaping () -> Void,
        onInstallUpdate: @escaping () -> Void
    ) {
        self.appearance = appearance
        self.shortcuts = shortcuts
        self.clipboardHistory = clipboardHistory
        self.extensions = extensions
        self.updater = updater
        self.onManageExtensions = onManageExtensions
        self.onInstallUpdate = onInstallUpdate
    }

    var scheme: ColorScheme {
        appearance.colorScheme
    }

    // MARK: - Navigation

    var controls: [SettingsControl] {
        switch tab {
        case .general: [.theme, .shortcut, .resetShortcut]
        case .extensions where openExtension != nil:
            (openExtension?.settings ?? []).flatMap { setting -> [SettingsControl] in
                [.removeAddress(settingID: setting.id), .address(settingID: setting.id), .saveAddress(settingID: setting.id)]
            }
        case .extensions: [.manageExtensions] + extensionsWithSettings.map { .extensionSettings(id: $0.id) }
        case .clipboard: [.clipboardHistory, .clearClipboardHistory]
        case .updates: [.automaticUpdates, .update]
        case .keyboard: []
        }
    }

    var extensionsWithSettings: [InstalledExtension] {
        extensions.installed.filter { !$0.settings.isEmpty }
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
        typedAddresses = [:]
        addressErrors = [:]
    }

    func openSettings(ofExtension id: String) {
        open(.extensions)
        openExtensionID = id
        selectedControl = openExtension?.settings.first.map { .address(settingID: $0.id) }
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
        case .saveAddress(let settingID): !typedAddress(of: settingID).isEmpty
        case .removeAddress(let settingID): savedAddress(of: settingID) != nil
        case .update: !updater.isBusy
        case .theme, .shortcut, .manageExtensions, .extensionSettings, .address, .clipboardHistory,
             .automaticUpdates: true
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
        case .manageExtensions: onManageExtensions()
        case .extensionSettings(let id): openSettings(ofExtension: id)
        case .address(let settingID), .saveAddress(let settingID): saveAddress(of: settingID)
        case .removeAddress(let settingID): setAddress(nil, of: settingID)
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
    func savedAddress(of settingID: String) -> URL? {
        openExtension.flatMap { extensions.settings.addresses(ofExtension: $0.id)[settingID] }
    }

    func typedAddress(of settingID: String) -> String {
        typedAddresses[settingID] ?? ""
    }

    func typeAddress(_ text: String, of settingID: String) {
        // The field writes its text back when it gains or loses the focus.
        guard text != typedAddress(of: settingID) else { return }
        typedAddresses[settingID] = text
        addressErrors[settingID] = nil
    }

    private func saveAddress(of settingID: String) {
        guard !typedAddress(of: settingID).isEmpty else { return }
        guard let address = ExtensionSettings.address(from: typedAddress(of: settingID)) else {
            addressErrors[settingID] = "Enter a full address that starts with https://."
            return
        }
        setAddress(address, of: settingID)
    }

    private func setAddress(_ address: URL?, of settingID: String) {
        guard let openExtension else { return }
        do {
            try extensions.settings.setAddress(address, of: settingID, ofExtension: openExtension.id)
            typedAddresses[settingID] = nil
            addressErrors[settingID] = nil
        } catch {
            addressErrors[settingID] = "Couldn’t change the address. \(error.localizedDescription)"
        }
    }
}
