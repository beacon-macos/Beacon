extension LauncherModel {
    var isShowingPage: Bool {
        if case .home = page { return false }
        return true
    }

    var isShowingExtensions: Bool {
        if case .extensions = page { return true }
        return false
    }

    var isShowingClipboardHistory: Bool {
        if case .clipboardHistory = page { return true }
        return false
    }

    var terminalSession: TerminalSession? {
        if case .terminal(let session) = page { return session }
        return nil
    }

    var isShowingTerminal: Bool {
        terminalSession != nil
    }

    var commandSession: ExtensionCommandSession? {
        if case .extensionCommand(let session) = page { return session }
        return nil
    }

    /// Whether the search field holds the text that a command works with, rather than a short search.
    var isEditingLongText: Bool {
        commandSession?.isLive ?? false
    }

    /// Whether the open live command runs for the typed text only when the person presses Return.
    var runsCommandOnReturn: Bool {
        guard let session = commandSession, session.isLive else { return false }
        return extensions.settings.trigger(ofExtension: session.installedExtension.id) == .returnKey
    }

    var isShowingUpdateNotice: Bool {
        updater.hasUnseenUpdate && !isShowingPage
    }
}
