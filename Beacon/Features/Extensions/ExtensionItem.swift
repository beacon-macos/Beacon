import Foundation

nonisolated enum ExtensionAction: Decodable, Hashable, Sendable {
    case open(target: String, application: String?)

    private enum CodingKeys: String, CodingKey {
        case type
        case target
        case application
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "open":
            self = .open(
                target: try container.decode(String.self, forKey: .target),
                application: try container.decodeIfPresent(String.self, forKey: .application)
            )
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unsupported action type “\(type)”."
            )
        }
    }

    /// Resolves an action target to a URL. Paths may start with `/` or `~`; anything else must be a URL with a scheme
    /// other than `file`, so a path is always recognized as one.
    static func url(forTarget target: String) -> URL? {
        if target.hasPrefix("/") || target.hasPrefix("~") {
            return URL(filePath: (target as NSString).expandingTildeInPath)
        }
        guard let url = URL(string: target), url.scheme?.isEmpty == false, !url.isFileURL else { return nil }
        return url
    }
}

nonisolated struct ExtensionItem: Decodable, Hashable, Sendable {
    /// Something else that can be done with the item, listed by ⌘K.
    struct Option: Decodable, Hashable, Sendable {
        let title: String
        var icon: ExtensionIcon?
        let action: ExtensionAction
    }

    /// As many as fit in the launcher together with the options that Beacon adds.
    static let maximumOptionCount = 8

    let title: String
    var subtitle: String?
    var icon: ExtensionIcon?
    let action: ExtensionAction
    var options: [Option]?
}
