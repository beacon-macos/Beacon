import AppKit
import Observation

struct IndexedApplication: Identifiable {
    let id: String
    let name: String
    let url: URL
    let modificationDate: Date?
    /// `nil` until the icon is loaded.
    var icon: NSImage?

    init(_ application: InstalledApplication, icon: NSImage?) {
        id = application.id
        name = application.name
        url = application.url
        modificationDate = application.modificationDate
        self.icon = icon
    }
}

/// Keeps the list of installed applications that the launcher searches.
@MainActor
@Observable
final class ApplicationIndex {
    private(set) var applications: [IndexedApplication] = []
    /// Whether the first search for applications is still running. Later refreshes keep the known ones available.
    private(set) var isIndexing = false

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var iconStyle: [String?] = []
    private let discoverApplications: @Sendable () -> [InstalledApplication]
    private let loadIcon: @Sendable (URL) -> NSImage

    init(
        discoverApplications: @escaping @Sendable () -> [InstalledApplication]
            = ApplicationDiscovery.installedApplications,
        loadIcon: @escaping @Sendable (URL) -> NSImage = ApplicationIcon.load
    ) {
        self.discoverApplications = discoverApplications
        self.loadIcon = loadIcon
    }

    /// Finds installed, updated, and removed applications. Cheap enough to run whenever the launcher appears.
    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        isIndexing = applications.isEmpty

        Task {
            let discoverApplications = discoverApplications
            let installed = await Task.detached(priority: .userInitiated) { discoverApplications() }.value
            let outdatedIcons = update(with: installed)
            isIndexing = false
            await loadIcons(for: outdatedIcons)
            isRefreshing = false
        }
    }

    /// Forgets a deleted application without waiting for the next refresh.
    func remove(_ url: URL) {
        let id = InstalledApplication(url: url).id
        applications.removeAll { $0.id == id }
        onChange?()
    }

    /// Makes the applications searchable before their icons load, and returns the ones that need a new icon.
    private func update(with installed: [InstalledApplication]) -> [InstalledApplication] {
        let known = Dictionary(uniqueKeysWithValues: applications.map { ($0.id, $0) })
        let currentIconStyle = ApplicationIcon.systemStyle()
        let isIconStyleChanged = currentIconStyle != iconStyle
        iconStyle = currentIconStyle

        let isListChanged = applications.map(\.id) != installed.map(\.id)
        let outdatedIcons = installed.filter { application in
            guard !isIconStyleChanged, let indexed = known[application.id], indexed.icon != nil else { return true }
            return indexed.modificationDate != application.modificationDate
        }
        if isListChanged || !outdatedIcons.isEmpty {
            applications = installed.map { IndexedApplication($0, icon: known[$0.id]?.icon) }
        }
        if isListChanged {
            onChange?()
        }
        return outdatedIcons
    }

    private func loadIcons(for outdated: [InstalledApplication]) async {
        guard !outdated.isEmpty else { return }
        let loadIcon = loadIcon
        let icons = await withTaskGroup(of: (String, NSImage).self) { group in
            for application in outdated {
                group.addTask(priority: .userInitiated) { (application.id, loadIcon(application.url)) }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        applications = applications.map { application in
            var application = application
            application.icon = icons[application.id] ?? application.icon
            return application
        }
        onChange?()
    }
}
