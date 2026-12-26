extension LauncherModel {
    func openTerminal(with command: String = "") {
        show(.terminal(terminal))
        terminal.start()
        terminal.type(command)
    }

    /// The view calls this once the search field shows the query. A query that changes while the field still reports
    /// it would leave the `>` in the field.
    func openTerminalIfRequested() {
        guard case .home = page, query.first == ">" else { return }
        openTerminal(with: String(query.dropFirst().drop(while: \.isWhitespace)))
    }

    func closeTerminal(showing message: String?) {
        guard isShowingTerminal else { return }
        show(.home)
        showError(message)
    }
}

// MARK: - Saved commands

extension LauncherModel {
    func openNewSavedCommand(_ command: String = "") {
        show(.newSavedCommand)
        query = command
    }

    func saveCommand(_ command: String) {
        savedCommands.add(command)
        let id = LauncherResult.savedCommand(command).id
        favorites.add(id)
        show(.home)
        if let index = results.firstIndex(where: { $0.id == id }) {
            selectResult(at: index)
        }
    }

    func deleteSavedCommand(_ command: String) {
        savedCommands.remove(command)
        favorites.remove(LauncherResult.savedCommand(command).id)
        rebuildResults()
    }

    /// The terminal can run only one program, which would take the command for its own input.
    func runSavedCommand(_ command: String) {
        guard !terminal.isRunningProgram else {
            showError(
                "“\(terminal.programName ?? "A program")” still runs in Quick Terminal. End it to run “\(command)”."
            )
            return
        }
        show(.terminal(terminal))
        terminal.run(command)
    }
}
