import AppKit

/// The font and the size of a cell, from which follows how many of them fit on the page.
enum TerminalMetrics {
    /// What the launcher's window has left between the search field and the footer.
    static let pageSize = CGSize(width: 720, height: 412)
    /// The margin at the left and the right. It is half as high at the top and the bottom.
    static let inset: CGFloat = 14
    private static let fontSize: CGFloat = 12
    static let font = font(weight: .regular)
    static let boldFont = font(weight: .bold)
    static let cellSize = CGSize(
        width: ("0" as NSString).size(withAttributes: [.font: font]).width,
        height: ceil(font.ascender - font.descender + font.leading)
    )

    static let screenSize = TerminalSize(
        columns: Int((pageSize.width - 2 * inset) / cellSize.width),
        rows: Int((pageSize.height - inset) / cellSize.height)
    )

    /// Prompts such as Powerlevel10k use symbols that only Nerd Fonts have, so an installed one provides them.
    private static let symbolFontFamily: String? = {
        let families = NSFontManager.shared.availableFontFamilies
        return families.first { $0 == "Symbols Nerd Font Mono" } ?? families.first { $0.hasSuffix("Nerd Font Mono") }
    }()

    private static func font(weight: NSFont.Weight) -> NSFont {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: weight)
        guard let symbolFontFamily else { return font }
        let symbols = NSFontDescriptor(fontAttributes: [.family: symbolFontFamily])
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.cascadeList: [symbols]]), size: fontSize) ?? font
    }

    static func frame(row: Int, column: Int, width: Int) -> NSRect {
        NSRect(
            x: inset + CGFloat(column) * cellSize.width,
            y: inset / 2 + CGFloat(row) * cellSize.height,
            width: CGFloat(width) * cellSize.width,
            height: cellSize.height
        )
    }
}
