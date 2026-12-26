import Foundation

extension ClipboardHistory {
    nonisolated struct Entry: Codable, Identifiable, Hashable, Sendable {
        let id: UUID
        let content: Content
        let date: Date
        let source: Source?

        var text: String? {
            if case .text(let text) = content { return text }
            return nil
        }

        var image: Image? {
            if case .image(let image) = content { return image }
            return nil
        }

        func hasSameContent(as other: Entry) -> Bool {
            if let image { return image.digest == other.image?.digest }
            return text == other.text
        }
    }

    nonisolated enum Content: Codable, Hashable, Sendable {
        case text(String)
        case image(Image)
    }

    /// The image itself is in a file of its own, so that the history does not keep all of them in memory.
    nonisolated struct Image: Codable, Hashable, Sendable {
        let type: String
        let width: Int
        let height: Int
        let byteCount: Int
        let digest: Data
        let thumbnail: Data

        var title: String {
            "Image \(width) × \(height)"
        }
    }

    nonisolated struct Source: Codable, Hashable, Sendable {
        let name: String
        let bundleIdentifier: String?

        static var beacon: Source {
            Source(name: "Beacon", bundleIdentifier: Bundle.main.bundleIdentifier)
        }
    }
}
