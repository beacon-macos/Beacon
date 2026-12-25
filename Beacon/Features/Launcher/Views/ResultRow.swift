import AppKit
import SwiftUI

struct ResultRow: View {
    let result: LauncherResult
    let isSelected: Bool
    let isFavorite: Bool
    let scheme: ColorScheme
    let onPointerMove: () -> Void
    let onRun: () -> Void

    var body: some View {
        Button(action: onRun) {
            HStack(spacing: 10) {
                if let thumbnail = result.thumbnail {
                    ClipboardThumbnail(image: thumbnail, scheme: scheme)
                }
                ResultIcon(icon: result.icon, symbolName: result.symbolName, tint: result.tint, scheme: scheme)

                RowText(
                    title: result.title,
                    titleLineLimit: result.titleLineLimit,
                    detail: result.subtitle,
                    scheme: scheme
                )

                Spacer(minLength: 12)

                if result.isExtensionCommand {
                    BeaconTag(title: "extension", scheme: scheme)
                }

                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.beaconMuted(scheme))
                        .accessibilityLabel("Favorite")
                }

                if isSelected {
                    // A symbol, because the font draws "↵" below the middle of the row.
                    Image(systemName: "return")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.beaconAccent(scheme))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 6)
            .modifier(RowChrome(isSelected: isSelected, scheme: scheme))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onContinuousHover { phase in
            if case .active = phase {
                onPointerMove()
            }
        }
    }
}
