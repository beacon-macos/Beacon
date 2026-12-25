import AppKit
import SwiftUI

struct LauncherSearchBar: View {
    @Bindable var model: LauncherModel
    let isFocused: FocusState<Bool>.Binding
    let scheme: ColorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .frame(width: 20, height: Self.lineHeight)
                .accessibilityHidden(true)

            if let chip = model.page.chip {
                PageChip(chip: chip, scheme: scheme, action: model.goBack)
            }

            if let session = model.terminalSession {
                Text(session.programName ?? session.shellName)
                    .font(.beacon(16))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: Self.lineHeight, alignment: .leading)
            } else if model.isEditingLongText {
                searchField(axis: .vertical)
                    .lineLimit(1...Self.maximumLineCount)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 3.5)
            } else {
                searchField(axis: .horizontal)
                    .frame(minHeight: Self.lineHeight)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }

    private static let lineHeight: CGFloat = 26
    /// Leaves room for the results below. Longer text scrolls.
    private static let maximumLineCount = 14

    private func searchField(axis: Axis) -> some View {
        TextField(model.page.searchPlaceholder, text: $model.query, axis: axis)
            .textFieldStyle(.plain)
            .font(.beacon(16))
            .foregroundStyle(Color.beaconInk(scheme))
            .tint(Color.beaconAccent(scheme))
            .focused(isFocused)
            .onSubmit(model.runSelected)
            .accessibilityIdentifier("launcherSearchField")
    }
}

private struct PageChip: View {
    let chip: LauncherPage.Chip
    let scheme: ColorScheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = chip.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: chip.symbolName)
                        .font(.system(size: 11))
                }
                Text(chip.title)
                    .font(.beacon(12, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.beaconAccent(scheme))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(Color.beaconSelection(scheme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("Back to all results")
        .accessibilityLabel(chip.accessibilityLabel)
        .accessibilityIdentifier(chip.accessibilityIdentifier)
    }
}
