import SwiftUI

struct SettingsTabBar: View {
    let model: SettingsModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SettingsTab.allCases) { tab in
                TabButton(
                    title: tab.rawValue,
                    isOpen: tab == model.tab,
                    hasKeyboardSelection: model.selectedControl == nil,
                    scheme: model.scheme
                ) {
                    model.open(tab)
                }
                .accessibilityLabel(tab.rawValue.capitalized)
                .accessibilityIdentifier("settingsTab-\(tab.rawValue)")
                .accessibilityAddTraits(tab == model.tab ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        // Lines the first title up with the content below it.
        .padding(.leading, 10)
        .frame(height: 34)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }
}

private struct TabButton: View {
    @State private var isHovered = false
    let title: String
    let isOpen: Bool
    /// Whether the arrow keys move through the tabs rather than the controls below them.
    let hasKeyboardSelection: Bool
    let scheme: ColorScheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.beacon(12, weight: isOpen ? .semibold : .regular))
                .foregroundStyle(foreground)
                .padding(.horizontal, 14)
                .frame(maxHeight: .infinity)
                .background(background)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var foreground: Color {
        guard isOpen else { return isHovered ? .beaconInk(scheme) : .beaconMuted(scheme) }
        return hasKeyboardSelection ? .beaconCanvas(scheme) : .beaconAccent(scheme)
    }

    private var background: Color {
        guard isOpen else { return .clear }
        return hasKeyboardSelection ? .beaconAccent(scheme) : .beaconSelection(scheme)
    }
}
