import AppKit

/// Draws application icons at the size the launcher shows them.
///
/// `NSWorkspace` returns images that are decoded when they are first drawn, which made the launcher stutter while
/// typing. Drawing them here, off the main actor, leaves only a small bitmap to show.
nonisolated enum ApplicationIcon {
    private static let pointSize = 20
    private static let scale = 2

    @Sendable static func load(for url: URL) -> NSImage {
        // The icon of a link, such as the one to Safari, has an alias arrow.
        let icon = NSWorkspace.shared.icon(forFile: url.resolvingSymlinksInPath().path)
        let pixelSize = pointSize * scale
        guard let colorSpace = CGColorSpace(name: CGColorSpace.displayP3),
              let context = CGContext(
                  data: nil,
                  width: pixelSize,
                  height: pixelSize,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return icon }

        let graphicsContext = NSGraphicsContext(cgContext: context, flipped: false)
        graphicsContext.imageInterpolation = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        icon.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        NSGraphicsContext.restoreGraphicsState()

        guard let bitmap = context.makeImage().map(NSBitmapImageRep.init(cgImage:)) else { return icon }
        bitmap.size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: bitmap.size)
        image.addRepresentation(bitmap)
        return image
    }

    /// Describes the icon style chosen in System Settings. Icons must be loaded again when it changes.
    static func systemStyle() -> [String?] {
        ["AppleInterfaceStyle", "AppleIconAppearanceTheme", "AppleIconAppearanceTintColor"].map {
            UserDefaults.standard.string(forKey: $0)
        }
    }
}
