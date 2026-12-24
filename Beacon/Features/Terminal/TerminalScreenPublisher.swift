import Foundation
import Synchronization

/// Draws what a program writes on a screen, and passes the screen to the main actor at most every few milliseconds,
/// however fast the program writes.
nonisolated final class TerminalScreenPublisher: Sendable {
    private struct State {
        var screen: TerminalScreen
        var isScheduled = false
    }

    private static let delay = DispatchTimeInterval.milliseconds(12)

    private let state: Mutex<State>
    private let onUpdate: @MainActor @Sendable (TerminalScreen) -> Void

    init(size: TerminalSize, onUpdate: @escaping @MainActor @Sendable (TerminalScreen) -> Void) {
        state = Mutex(State(screen: TerminalScreen(size: size)))
        self.onUpdate = onUpdate
    }

    /// Returns what the terminal answers when the program asks it something.
    func append(_ data: Data) -> Data {
        change { screen in
            screen.append(data)
            return screen.takeReply()
        }
    }

    func clearScrollback() {
        change { $0.clearScrollback() }
    }

    private func change<Result: Sendable>(_ change: (inout TerminalScreen) -> Result) -> Result {
        let (result, needsSchedule) = state.withLock { state in
            defer { state.isScheduled = true }
            return (change(&state.screen), !state.isScheduled)
        }
        if needsSchedule {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay) { [self] in publish() }
        }
        return result
    }

    @MainActor
    private func publish() {
        let screen = state.withLock { state in
            state.isScheduled = false
            return state.screen
        }
        onUpdate(screen)
    }
}
