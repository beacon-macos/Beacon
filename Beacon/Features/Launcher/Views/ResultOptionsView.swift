import AppKit
import SwiftUI

/// The options of the selected result, above the footer. A click next to them closes them.
struct ResultOptionsView: View {
    let menu: ResultOptionsMenu
    let scheme: ColorScheme
    let onSelect: (Int) -> Void
    let onChoose: (Int) -> Void
    let onClose: () -> Void
    /// Options appearing under a pointer that has not moved must not take the selection from the keyboard.
    @State private var lastPointerLocation = NSEvent.mouseLocation

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(perform: onClose)
            .accessibilityHidden(true)
            .overlay(alignment: .bottomTrailing) {
                list
                    .padding(10)
            }
    }

    private var list: some View {
        VStack(spacing: 0) {
            Text(menu.result.title)
                .font(.beacon(11))
                .foregroundStyle(Color.beaconMuted(scheme))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .frame(height: 28)
            BeaconRule(scheme: scheme)
            ForEach(Array(menu.options.enumerated()), id: \.offset) { index, option in
                let isSelected = index == menu.selectedIndex
                ResultOptionRow(
                    option: option,
                    isSelected: isSelected,
                    isConfirming: isSelected && menu.isConfirming,
                    scheme: scheme,
                    onPointerMove: { selectFromPointer(index) },
                    onChoose: { onChoose(index) }
                )
            }
        }
        .frame(width: 320)
        .background(Color.beaconCanvas(scheme))
        .overlay {
            Rectangle()
                .strokeBorder(Color.beaconBorder(scheme))
                .allowsHitTesting(false)
        }
        // Otherwise every row and text casts its own shadow inside the list.
        .compositingGroup()
        .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.15), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Options for \(menu.result.title)")
        .accessibilityIdentifier("resultOptions")
    }

    private func selectFromPointer(_ index: Int) {
        let pointerLocation = NSEvent.mouseLocation
        guard pointerLocation != lastPointerLocation else { return }
        lastPointerLocation = pointerLocation
        onSelect(index)
    }
}

private struct ResultOptionRow: View {
    let option: ResultOption
    let isSelected: Bool
    let isConfirming: Bool
    let scheme: ColorScheme
    let onPointerMove: () -> Void
    let onChoose: () -> Void

    var body: some View {
        Button(action: onChoose) {
            HStack(spacing: 10) {
                Group {
                    if let icon = option.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image(systemName: option.symbolName)
                            .font(.system(size: 12))
                            .foregroundStyle(option.isDestructive ? color : Color.beaconMuted(scheme))
                    }
                }
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)

                Text(title)
                    .font(.beacon(12.5))
                    .foregroundStyle(color)
                    .lineLimit(1)

                Spacer(minLength: 12)

                if isSelected {
                    Image(systemName: "return")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.beaconAccent(scheme))
                        .accessibilityHidden(true)
                }
            }
            .modifier(RowChrome(isSelected: isSelected, scheme: scheme))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("resultOption")
        .onContinuousHover { phase in
            if case .active = phase {
                onPointerMove()
            }
        }
    }

    private var title: String {
        isConfirming ? option.confirmationTitle ?? option.title : option.title
    }

    private var color: Color {
        option.isDestructive ? .beaconError(scheme) : .beaconInk(scheme)
    }
}
