import Foundation

@MainActor
final class ExtensionCommandRunner {
    typealias Outcome = Result<[ExtensionItem], Error>

    var onFinish: ((ExtensionCommandSession, Outcome) -> Void)?

    private let settings: ExtensionSettings
    private var liveRun: Task<Void, Never>?

    init(settings: ExtensionSettings) {
        self.settings = settings
    }

    func run(_ session: ExtensionCommandSession) {
        Task { await execute(session) }
    }

    func runLive(_ session: ExtensionCommandSession, query: String, after delay: Duration? = nil) {
        cancelLiveRun()
        liveRun = Task {
            if let delay {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
            }
            await execute(session, query: query)
        }
    }

    func cancelLiveRun() {
        liveRun?.cancel()
    }

    private func execute(_ session: ExtensionCommandSession, query: String? = nil) async {
        let installedExtension = session.installedExtension
        let outcome = await ExtensionRuntime.run(
            session.commandID,
            in: installedExtension,
            query: query,
            sender: .posting(with: installedExtension.settings, values: settings.values(for: installedExtension))
        )
        guard !Task.isCancelled else { return }
        onFinish?(session, outcome)
    }
}
