import AppKit
import Observation

struct IndexedApplication: Identifiable {
    /// The standardized path of the application.
    let id: String
    let name: String
    let url: URL
    let icon: NSImage

    init(url: URL, icon: NSImage) {
        self.url = url
        self.icon = icon
        id = url.standardizedFileURL.path
        name = url.deletingPathExtension().lastPathComponent
    }
}

/// Keeps the list of installed applications that the launcher searches.
@MainActor
@Observable
final class ApplicationIndex {
    private(set) var applications: [IndexedApplication] = []
    private(set) var isIndexing = false

    @ObservationIgnored var onChange: (() -> Void)?

    private let workspace: Workspace
    private let discoverApplications: @Sendable () -> [URL]

    init(
        workspace: Workspace,
        discoverApplications: @escaping @Sendable () -> [URL] = ApplicationDiscovery.installedApplicationURLs
    ) {
        self.workspace = workspace
        self.discoverApplications = discoverApplications
    }

    func load() {
        update(onlyWhenNew: false)
    }

    func checkForNewApplications() {
        update(onlyWhenNew: true)
    }

    private func update(onlyWhenNew: Bool) {
        guard !isIndexing else { return }
        isIndexing = true
        let indexedPaths = Set(applications.map(\.id))

        Task {
            let discoverApplications = discoverApplications
            let urls = await Task.detached(priority: .utility) { discoverApplications() }.value
            if !onlyWhenNew || ApplicationDiscovery.containsNewApplication(in: urls, indexedPaths: indexedPaths) {
                applications = urls.map { IndexedApplication(url: $0, icon: workspace.icon(forFile: $0.path)) }
                onChange?()
            }
            isIndexing = false
        }
    }
}
