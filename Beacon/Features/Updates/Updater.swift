import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class Updater {
    enum Phase: Equatable {
        case idle
        case downloading
        case ready
        case installed
        case failed(String)
    }

    nonisolated static let repositoryName = "dhkey/Beacon"
    nonisolated static let latestReleaseURL = URL(string: "https://api.github.com/repos/\(repositoryName)/releases/latest")!
    nonisolated static let downloadsURL = URL(string: "https://github.com/\(repositoryName)/releases/download")!
    nonisolated static let backgroundRelaunchArgument = "--updated-in-background"

    private(set) var release: Release?
    private(set) var phase = Phase.idle
    private(set) var isChecking = false
    private(set) var checkErrorMessage: String?
    private(set) var lastCheckDate: Date?
    private(set) var hasUnseenUpdate = false

    var automaticallyInstallsUpdates: Bool {
        didSet {
            defaults.set(automaticallyInstallsUpdates, forKey: Keys.automaticallyInstallsUpdates)
            if automaticallyInstallsUpdates, canInstallUpdate {
                Task { await prepareUpdate() }
            }
        }
    }

    var onChange: (() -> Void)?
    var onUpdatePrepared: (() -> Void)?
    var onDidInstallUpdate: ((VerifiedUpdate) -> Void)?

    let currentVersion: String
    private let applicationURL: URL
    private let bundleIdentifier: String?
    private let latestReleaseURL: URL
    private let downloadsURL: URL
    private let signingPublicKeys: [String]
    private let session: URLSession
    private let defaults: UserDefaults
    private var preparation: Task<Void, Never>?
    private var preparedUpdate: VerifiedUpdate?

    init(
        defaults: UserDefaults = .standard,
        currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
        applicationURL: URL = Bundle.main.bundleURL,
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        latestReleaseURL: URL = Updater.latestReleaseURL,
        downloadsURL: URL = Updater.downloadsURL,
        signingPublicKeys: [String] = Updater.signingPublicKeys,
        session: URLSession = .shared
    ) {
        self.defaults = defaults
        self.currentVersion = currentVersion
        self.applicationURL = applicationURL
        self.bundleIdentifier = bundleIdentifier
        self.latestReleaseURL = latestReleaseURL
        self.downloadsURL = downloadsURL
        self.signingPublicKeys = signingPublicKeys
        self.session = session
        automaticallyInstallsUpdates = defaults.bool(forKey: Keys.automaticallyInstallsUpdates)
        lastCheckDate = defaults.object(forKey: Keys.lastCheckDate) as? Date

        if let lastSeenVersion = defaults.string(forKey: Keys.lastSeenVersion) {
            hasUnseenUpdate = currentVersion.isNewerVersion(than: lastSeenVersion)
        } else if lastCheckDate != nil {
            // Versions without the update notice leave only the date behind.
            hasUnseenUpdate = true
        } else {
            defaults.set(currentVersion, forKey: Keys.lastSeenVersion)
        }
    }

    var changelogURL: URL {
        URL(string: "https://github.com/\(Self.repositoryName)/blob/v\(currentVersion)/CHANGELOG.md")!
    }

    func markUpdateAsSeen() {
        guard hasUnseenUpdate else { return }
        hasUnseenUpdate = false
        defaults.set(currentVersion, forKey: Keys.lastSeenVersion)
    }

    /// A read-only disk image, a translocated copy, or an installation owned by another user falls back to the release page.
    var canInstallUpdate: Bool {
        guard release?.archive != nil else { return false }
        if case .failed = phase { return false }
        let fileManager = FileManager.default
        return fileManager.isWritableFile(atPath: applicationURL.path)
            && fileManager.isWritableFile(atPath: applicationURL.deletingLastPathComponent().path)
    }

    var isBusy: Bool {
        isChecking || phase == .downloading || phase == .installed
    }

    func checkForUpdates() async {
        switch phase {
        case .downloading, .ready, .installed: return
        case .idle, .failed: break
        }
        guard !isChecking else { return }
        isChecking = true
        checkErrorMessage = nil
        onChange?()

        do {
            let feed = try await Self.download(latestReleaseURL, limit: DownloadLimit.feed, session: session)
            let latestRelease = try Self.release(from: feed, downloadsURL: downloadsURL)
            release = latestRelease.version.isNewerVersion(than: currentVersion) ? latestRelease : nil
            phase = .idle
            lastCheckDate = .now
            defaults.set(lastCheckDate, forKey: Keys.lastCheckDate)
        } catch {
            checkErrorMessage = error.localizedDescription
        }
        isChecking = false
        onChange?()

        if automaticallyInstallsUpdates, canInstallUpdate {
            await prepareUpdate()
        }
    }

    func prepareUpdate() async {
        if let preparation {
            await preparation.value
            return
        }
        guard phase == .idle, canInstallUpdate, let release, let archive = release.archive else { return }

        let task = Task {
            phase = .downloading
            onChange?()
            do {
                guard let signatureURL = archive.signatureURL else { throw UpdateError.missingReleaseSignature }
                let signature = try await Self.download(signatureURL, limit: DownloadLimit.signature, session: session)
                let data = try await Self.download(archive.url, limit: DownloadLimit.archive, session: session)
                let applicationURL = applicationURL
                let bundleIdentifier = bundleIdentifier
                let signingPublicKeys = signingPublicKeys
                preparedUpdate = try await Task.detached(priority: .utility) {
                    try Self.unpack(
                        data,
                        archive: archive,
                        signature: signature,
                        publicKeys: signingPublicKeys,
                        version: release.version,
                        bundleIdentifier: bundleIdentifier,
                        replacing: applicationURL
                    )
                }.value
                phase = .ready
            } catch {
                phase = .failed(error.localizedDescription)
            }
            onChange?()
            if phase == .ready {
                onUpdatePrepared?()
            }
        }
        preparation = task
        await task.value
        preparation = nil
    }

    func installUpdate() async {
        await prepareUpdate()
        installAndRelaunch(inBackground: false)
    }

    func installAndRelaunch(inBackground: Bool) {
        guard phase == .ready else { return }
        do {
            try installPreparedUpdate()
            try relaunch(inBackground: inBackground)
        } catch {
            phase = .failed(error.localizedDescription)
            onChange?()
        }
    }

    /// The running process keeps its code mapped, so it can be replaced right before relaunching.
    func installPreparedUpdate() throws {
        guard phase == .ready, let preparedUpdate else { return }
        let preparedApplicationURL = preparedUpdate.applicationURL
        _ = try FileManager.default.replaceItemAt(applicationURL, withItemAt: preparedApplicationURL)
        try? FileManager.default.removeItem(at: preparedApplicationURL.deletingLastPathComponent())
        self.preparedUpdate = nil
        phase = .installed
        onDidInstallUpdate?(VerifiedUpdate(applicationURL: applicationURL, codeHash: preparedUpdate.codeHash))
        onChange?()
    }

    /// Quits Beacon and opens it again once this process has exited, because a second instance quits immediately.
    private func relaunch(inBackground: Bool) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        // In the background, `open -g` keeps the app the person is typing in active.
        let openArguments = inBackground
            ? ["-g", applicationURL.path, "--args", Self.backgroundRelaunchArgument]
            : [applicationURL.path]
        process.arguments = [
            "-c",
            #"while /bin/kill -0 "$0" 2>/dev/null; do /bin/sleep 0.2; done; exec /usr/bin/open "$@""#,
            String(ProcessInfo.processInfo.processIdentifier)
        ] + openArguments
        try process.run()
        NSApp.terminate(nil)
    }

    /// Stops once the response exceeds `limit` bytes, even when the server announced a smaller size or none.
    @concurrent
    nonisolated static func download(_ url: URL, limit: Int, session: URLSession) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (bytes, response) = try await session.bytes(for: request)
            defer { bytes.task.cancel() }
            if let response = response as? HTTPURLResponse, response.statusCode != 200 {
                throw UpdateError.download("GitHub returned HTTP \(response.statusCode).")
            }
            guard response.expectedContentLength <= limit else { throw UpdateError.tooLarge }

            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw UpdateError.tooLarge }
                data.append(byte)
            }
            return data
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.download(error.localizedDescription)
        }
    }

    private enum DownloadLimit {
        static let feed = 2_000_000
        static let archive = 100_000_000
        static let signature = 1_000
    }

    private enum Keys {
        static let automaticallyInstallsUpdates = "automaticallyInstallsUpdates"
        static let lastCheckDate = "lastUpdateCheckDate"
        static let lastSeenVersion = "lastSeenVersion"
    }
}
