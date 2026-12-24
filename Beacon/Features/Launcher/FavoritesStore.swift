import Foundation
import Observation

/// The identifiers of favorite results, in the order the launcher shows them.
@MainActor
@Observable
final class FavoritesStore {
    private(set) var ids: [String] {
        didSet { defaults.set(ids, forKey: Self.key) }
    }

    static let key = "launcherFavoriteIDs"
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        ids = Self.unique(defaults.stringArray(forKey: Self.key) ?? [LauncherResultID.settings])
    }

    func contains(_ id: String) -> Bool {
        ids.contains(id)
    }

    func add(_ id: String) {
        guard !contains(id) else { return }
        ids.append(id)
    }

    func remove(_ id: String) {
        ids.removeAll { $0 == id }
    }

    func toggle(_ id: String) {
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
        } else {
            ids.append(id)
        }
    }

    /// Returns `false` when either result is not a favorite.
    func swap(_ id: String, with otherID: String) -> Bool {
        guard let index = ids.firstIndex(of: id), let otherIndex = ids.firstIndex(of: otherID) else { return false }
        ids.swapAt(index, otherIndex)
        return true
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
