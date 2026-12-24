import Darwin
import Foundation
import Synchronization

/// The size of the terminal page in characters. The launcher does not resize, so it never changes.
nonisolated struct TerminalSize: Equatable, Sendable {
    let columns: Int
    let rows: Int
}

/// A shell whose input and output are a terminal, so that it completes commands and runs programs such as vim.
nonisolated final class PseudoTerminal: Sendable {
    private struct State {
        /// `nil` once everything is read.
        var descriptor: Int32?
        var isFinished = false
    }

    private let processIdentifier: pid_t
    private let state: Mutex<State>
    /// Writing waits while the program does not read, so it must not happen on the main thread.
    private let writeQueue = DispatchQueue(label: "Beacon.terminal.write")

    init(
        executableURL: URL, arguments: [String], environment: [String: String], directory: URL, size: TerminalSize
    ) throws {
        // Only calls that are safe between fork and exec may run in the child, so everything is prepared here.
        let path = strdup(executableURL.path)
        let directoryPath = strdup(directory.path)
        var argumentPointers: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) }
        argumentPointers.append(nil)
        var environmentPointers: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0)=\($1)") }
        environmentPointers.append(nil)
        defer {
            free(path)
            free(directoryPath)
            argumentPointers.forEach { free($0) }
            environmentPointers.forEach { free($0) }
        }
        var windowSize = winsize(ws_row: UInt16(size.rows), ws_col: UInt16(size.columns), ws_xpixel: 0, ws_ypixel: 0)
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        let descriptorLimit = min(getdtablesize(), 10_240)

        var descriptor: Int32 = -1
        let processIdentifier = forkpty(&descriptor, nil, nil, &windowSize)
        if processIdentifier == 0 {
            // Everything after the standard input, output, and error belongs to Beacon.
            var inherited: Int32 = 3
            while inherited < descriptorLimit {
                close(inherited)
                inherited += 1
            }
            sigprocmask(SIG_SETMASK, &noSignals, nil)
            signal(SIGPIPE, SIG_DFL)
            chdir(directoryPath)
            execve(path, &argumentPointers, &environmentPointers)
            _exit(127)
        }
        guard processIdentifier > 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EAGAIN) }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        self.processIdentifier = processIdentifier
        state = Mutex(State(descriptor: descriptor))
    }

    /// Reads on a thread of its own, and calls `onExit` with the exit code after the last output.
    func start(onOutput: @escaping @Sendable (Data) -> Void, onExit: @escaping @Sendable (Int32) -> Void) {
        guard let descriptor = state.withLock({ $0.descriptor }) else { return }
        Thread.detachNewThread { [self] in
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while true {
                let count = read(descriptor, &buffer, buffer.count)
                if count > 0 {
                    onOutput(Data(buffer[..<count]))
                } else if count == 0 || errno != EINTR {
                    break
                }
            }
            onExit(waitForExit())
            writeQueue.async { [self] in
                state.withLock { state in
                    state.descriptor.map { _ = close($0) }
                    state.descriptor = nil
                }
            }
        }
    }

    func write(_ data: Data) {
        writeQueue.async { [self] in
            guard let descriptor = state.withLock({ $0.descriptor }) else { return }
            var remaining = data
            while !remaining.isEmpty {
                let count = remaining.withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
                if count > 0 {
                    remaining = Data(remaining.dropFirst(count))
                } else if errno != EINTR {
                    return
                }
            }
        }
    }

    /// The process group of the program that the shell runs in the foreground, or `nil` while there is none.
    var foregroundProgram: pid_t? {
        state.withLock { state in
            guard let descriptor = state.descriptor, !state.isFinished else { return nil }
            let group = tcgetpgrp(descriptor)
            return group > 0 && group != processIdentifier ? group : nil
        }
    }

    var currentDirectory: URL? {
        state.withLock { state in
            guard !state.isFinished else { return nil }
            var information = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard proc_pidinfo(processIdentifier, PROC_PIDVNODEPATHINFO, 0, &information, size) == size else {
                return nil
            }
            let path = withUnsafeBytes(of: &information.pvi_cdir.vip_path) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            return path.isEmpty ? nil : URL(filePath: path, directoryHint: .isDirectory)
        }
    }

    /// Unlike `proc_name`, this also knows the programs of other users, such as sudo and top.
    static func name(ofProcess identifier: pid_t) -> String? {
        var request = [CTL_KERN, KERN_PROC, KERN_PROC_PID, identifier]
        var information = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        guard sysctl(&request, u_int(request.count), &information, &size, nil, 0) == 0, size > 0 else { return nil }
        let name = withUnsafeBytes(of: &information.kp_proc.p_comm) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return name.isEmpty ? nil : name
    }

    func send(signal: Int32, toGroup group: pid_t) {
        // A negative number stands for the whole group.
        kill(-group, signal)
    }

    func hangUp() {
        state.withLock { state in
            guard !state.isFinished else { return }
            kill(processIdentifier, SIGHUP)
        }
    }

    private func waitForExit() -> Int32 {
        // The identifier stays reserved until `waitpid`, so a signal cannot reach another process.
        var information = siginfo_t()
        while waitid(P_PID, id_t(processIdentifier), &information, WEXITED | WNOWAIT) == -1, errno == EINTR {}
        return state.withLock { state in
            state.isFinished = true
            var status: Int32 = 0
            waitpid(processIdentifier, &status, 0)
            let signal = status & 0x7F
            return signal == 0 ? (status >> 8) & 0xFF : 128 + signal
        }
    }
}
