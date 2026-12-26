import AppKit
import Observation

enum SetupControl: CaseIterable {
    case clipboardHistory
    case automaticUpdates
    case openAtLogin
    case finish
}

/// Asks on the first launch which optional features to turn on. Nothing is applied until the person finishes.
@MainActor
@Observable
final class SetupModel {
    private(set) var isNeeded: Bool
    private(set) var selectedControl = SetupControl.clipboardHistory
    var keepsClipboardHistory = false
    var installsUpdatesAutomatically = false
    var opensAtLogin = false

    @ObservationIgnored var onFinish: (() -> Void)?

    private let clipboardHistory: ClipboardHistory
    private let updater: Updater
    private let loginItem: LoginItem
    private let defaults: UserDefaults

    init(clipboardHistory: ClipboardHistory, updater: Updater, loginItem: LoginItem, defaults: UserDefaults) {
        self.clipboardHistory = clipboardHistory
        self.updater = updater
        self.loginItem = loginItem
        self.defaults = defaults
        // Versions without the setup leave these behind, and asking again could delete a saved history.
        let wasUsedBefore = updater.lastCheckDate != nil || clipboardHistory.hasSavedHistory
        isNeeded = !defaults.bool(forKey: Self.isFinishedKey) && !wasUsedBefore
        if wasUsedBefore {
            defaults.set(true, forKey: Self.isFinishedKey)
        }
    }

    func finish() {
        guard isNeeded else { return }
        clipboardHistory.isEnabled = keepsClipboardHistory
        updater.automaticallyInstallsUpdates = installsUpdatesAutomatically
        loginItem.setEnabled(opensAtLogin)
        defaults.set(true, forKey: Self.isFinishedKey)
        isNeeded = false
        onFinish?()
    }

    func moveSelection(by offset: Int) {
        guard let control = selectedControl.neighbor(at: offset) else { return }
        selectedControl = control
    }

    func activateSelectedControl() {
        switch selectedControl {
        case .clipboardHistory: keepsClipboardHistory.toggle()
        case .automaticUpdates: installsUpdatesAutomatically.toggle()
        case .openAtLogin: opensAtLogin.toggle()
        case .finish: finish()
        }
    }

    /// Space and Tab stay with macOS, whose keyboard navigation uses them to reach and press controls.
    func handleKeyDown(_ event: NSEvent) -> Bool {
        if event.isCommandW {
            finish()
            return true
        }
        guard event.shortcutModifiers.isEmpty else { return false }
        switch event.keyCode {
        case KeyCode.upArrow: moveSelection(by: -1)
        case KeyCode.downArrow: moveSelection(by: 1)
        case KeyCode.escape: finish()
        case KeyCode.return, KeyCode.keypadEnter:
            if !event.isARepeat { activateSelectedControl() }
        default: return false
        }
        return true
    }

    static let isFinishedKey = "setupFinished"
}
