import AppKit
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

nonisolated enum ClipboardImage {
    private typealias PixelSize = (width: Int, height: Int)

    static let maximumCopiedByteCount = 100_000_000
    static let maximumSavedByteCount = 25_000_000
    static let thumbnailSize = CGSize(width: 72, height: 40)
    private static let maximumPixelCount = 100_000_000
    private static let maximumSideLength = 100_000
    private static let displayScale = 2.0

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
                  let source = imageSource(for: copied),
                  let size = pixelSize(of: source),
                  size.width * size.height <= maximumPixelCount,
                  let thumbnail = thumbnail(of: source, pixelSize: size) else { return nil }

            let isUncompressed = type.rawValue == UTType.tiff.identifier
            guard let data = isUncompressed ? png(from: source) : copied,
                  data.count <= maximumSavedByteCount else { return nil }
            return (data, ClipboardHistory.Image(
                type: isUncompressed ? UTType.png.identifier : type.rawValue,
                width: size.width,
                height: size.height,
                byteCount: data.count,
                digest: Data(SHA256.hash(data: data)),
                thumbnail: thumbnail
            ))
        }
    }

    @concurrent
    static func decode(_ data: Data, fitting size: CGSize) async -> CGImage? {
        autoreleasepool {
            guard let source = imageSource(for: data), let pixelSize = pixelSize(of: source) else { return nil }
            return scaledImage(of: source, pixelSize: pixelSize, fitting: size)
        }
    }

    private static func imageSource(for data: Data) -> CGImageSource? {
        CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    private static func pixelSize(of source: CGImageSource) -> PixelSize? {
        let validSideLengths = 1...maximumSideLength
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              validSideLengths.contains(width), validSideLengths.contains(height) else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? CGImagePropertyOrientation.up.rawValue
        let isTurnedSideways = orientation >= CGImagePropertyOrientation.leftMirrored.rawValue
        return isTurnedSideways ? (height, width) : (width, height)
    }

    private static func thumbnail(of source: CGImageSource, pixelSize: PixelSize) -> Data? {
        scaledImage(of: source, pixelSize: pixelSize, fitting: thumbnailSize).flatMap { image in
            png { CGImageDestinationAddImage($0, image, nil) }
        }
    }

    private static func scaledImage(of source: CGImageSource, pixelSize: PixelSize, fitting size: CGSize) -> CGImage? {
        let (width, height) = pixelSize
        let scale = min(1, displayScale * min(size.width / Double(width), size.height / Double(height)))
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
