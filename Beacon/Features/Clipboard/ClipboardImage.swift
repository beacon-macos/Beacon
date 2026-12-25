import AppKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

nonisolated enum ClipboardImage {
    static let maximumCopiedByteCount = 100_000_000
    static let maximumSavedByteCount = 25_000_000
    static let thumbnailSize = CGSize(width: 72, height: 40)
    private static let maximumPixelCount = 100_000_000

    /// Applications often offer the same image in several formats. The first ones keep animation and transparency.
    static let pasteboardTypes = [UTType.gif, .png, .heic, .jpeg, .tiff].map { NSPasteboard.PasteboardType($0.identifier) }

    /// Decoding a large image takes a while and a lot of memory, so it runs off the main actor and frees it at once.
    @concurrent
    static func prepare(
        _ copied: Data,
        type: NSPasteboard.PasteboardType
    ) async -> (data: Data, image: ClipboardHistory.Image)? {
        autoreleasepool {
            guard copied.count <= maximumCopiedByteCount,
                  let source = CGImageSourceCreateWithData(copied as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let (width, height) = size(of: source),
                  width * height <= maximumPixelCount,
                  let thumbnail = thumbnail(of: source, width: width, height: height) else { return nil }

            let isUncompressed = type.rawValue == UTType.tiff.identifier
            guard let data = isUncompressed ? png(from: source) : copied,
                  data.count <= maximumSavedByteCount else { return nil }
            return (data, ClipboardHistory.Image(
                type: isUncompressed ? UTType.png.identifier : type.rawValue,
                width: width,
                height: height,
                byteCount: data.count,
                digest: Data(SHA256.hash(data: data)),
                thumbnail: thumbnail
            ))
        }
    }

    private static func size(of source: CGImageSource) -> (width: Int, height: Int)? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...100_000).contains(width), (1...100_000).contains(height) else { return nil }
        let isRotated = (properties[kCGImagePropertyOrientation] as? UInt32 ?? 1) > 4
        return isRotated ? (height, width) : (width, height)
    }

    @concurrent
    static func decode(_ data: Data, fitting size: CGSize) async -> CGImage? {
        autoreleasepool {
            guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let (width, height) = self.size(of: source) else { return nil }
            return scaledImage(of: source, width: width, height: height, fitting: size)
        }
    }

    private static func thumbnail(of source: CGImageSource, width: Int, height: Int) -> Data? {
        scaledImage(of: source, width: width, height: height, fitting: thumbnailSize).flatMap { image in
            png { CGImageDestinationAddImage($0, image, nil) }
        }
    }

    /// Has two pixels for each point of `size`, but never more than the original.
    private static func scaledImage(
        of source: CGImageSource,
        width: Int,
        height: Int,
        fitting size: CGSize
    ) -> CGImage? {
        let scale = min(1, 2 * min(size.width / Double(width), size.height / Double(height)))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCache: false,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(Double(max(width, height)) * scale))
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func png(from source: CGImageSource) -> Data? {
        png { CGImageDestinationAddImageFromSource($0, source, 0, nil) }
    }

    private static func png(_ addImage: (CGImageDestination) -> Void) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        addImage(destination)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
