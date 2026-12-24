import AppKit
import SwiftUI

/// The search field, with a chip in front of it while a page is open.
struct LauncherSearchBar: View {
    @Bindable var model: LauncherModel
    let isFocused: FocusState<Bool>.Binding
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .frame(width: 20)
                .accessibilityHidden(true)

            if let chip = model.page.chip {
                PageChip(chip: chip, scheme: scheme, action: model.goBack)
            }

            if model.isShowingTerminal {
                // Commands are typed into the shell itself.
                Text(model.terminal.programName ?? model.terminal.shellName)
                    .font(.beacon(16))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                searchField
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
    }

    private var searchField: some View {
        TextField(model.page.searchPlaceholder, text: $model.query)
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
