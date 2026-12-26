import AppKit
import SwiftUI

struct RowText: View {
    let title: String
    var titleLineLimit = 1
    var note: String?
    let detail: String
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .lineLimit(titleLineLimit)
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

struct RowChrome: ViewModifier {
    let isSelected: Bool
    let scheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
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

struct ReturnSymbol: View {
    let scheme: ColorScheme

    var body: some View {
        // A symbol, because the font draws "↵" below the middle of the row.
        Image(systemName: "return")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Color.beaconAccent(scheme))
            .accessibilityHidden(true)
    }
}

extension View {
    func onPointerMove(perform action: @escaping () -> Void) -> some View {
        onContinuousHover { phase in
            if case .active = phase {
                action()
            }
        }
    }
}
