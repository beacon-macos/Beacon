import AppKit
import SwiftUI

/// Holds the decrypted image only in memory, and only while it is shown.
struct ClipboardImagePreview {
    static let size = CGSize(width: 680, height: 350)

    let entry: ClipboardHistory.Entry
    var image: CGImage?
}

struct ClipboardImagePreviewView: View {
    let preview: ClipboardImagePreview
    let scheme: ColorScheme

    var body: some View {
        VStack(spacing: 10) {
            Group {
                if let image = preview.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
                        .frame(maxWidth: originalSize.width, maxHeight: originalSize.height)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(maxWidth: ClipboardImagePreview.size.width, maxHeight: .infinity)
            Text(preview.entry.image?.title ?? "")
                .font(.beacon(11))
                .foregroundStyle(Color.beaconMuted(scheme))
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.beaconCanvas(scheme))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(preview.entry.image?.title ?? "")
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("clipboardImagePreview")
    }

    private var originalSize: CGSize {
        CGSize(width: preview.entry.image?.width ?? 0, height: preview.entry.image?.height ?? 0)
    }
}
