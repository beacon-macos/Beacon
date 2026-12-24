import SwiftUI

struct ThemePicker: View {
    @Binding var theme: AppTheme
    let scheme: ColorScheme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTheme.allCases) { option in
                Button {
                    theme = option
                } label: {
                    BeaconSegment(
                        title: option.displayName.lowercased(),
                        isSelected: option == theme,
                        scheme: scheme
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)).allowsHitTesting(false))
        .fixedSize()
        .accessibilityRepresentation {
            Picker("Theme", selection: $theme) {
                ForEach(AppTheme.allCases) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}
