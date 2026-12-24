import AppKit
import SwiftUI

// Pieces that every row of the launcher is built from.

/// A single line with the title first and the detail in the space that is left.
struct RowText: View {
    let title: String
    var note: String?
    let detail: String
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.beacon(13, weight: .medium))
                .foregroundStyle(Color.beaconInk(scheme))
                .layoutPriority(1)
            if let note {
                Text(note)
                    .font(.beacon(11))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .fixedSize()
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(.beacon(11.5))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .frame(minWidth: 140, alignment: .leading)
                    .help(detail)
            }
        }
        .lineLimit(1)
    }
}

/// Full-width row with an accent bar on its leading edge while it is selected.
struct RowChrome: ViewModifier {
    let isSelected: Bool
    let scheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .frame(height: 34)
            .contentShape(Rectangle())
            .background(isSelected ? Color.beaconSelection(scheme) : .clear)
            .overlay(alignment: .leading) {
                if isSelected {
                    Rectangle()
                        .fill(Color.beaconAccent(scheme))
                        .frame(width: 2)
                }
            }
    }
}

struct ResultIcon: View {
    let icon: NSImage?
    let symbolName: String
    let tint: BeaconTint
    let scheme: ColorScheme

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: symbolName)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.beaconTint(tint, scheme))
            }
        }
        .frame(width: 20, height: 20)
    }
}
