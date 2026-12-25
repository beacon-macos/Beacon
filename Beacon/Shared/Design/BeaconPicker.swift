import SwiftUI

struct BeaconPicker<Option: Identifiable & Hashable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    let scheme: ColorScheme
    let name: (Option) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                Button {
                    selection = option
                } label: {
                    BeaconSegment(
                        title: name(option).lowercased(),
                        isSelected: option == selection,
                        scheme: scheme
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)).allowsHitTesting(false))
        .fixedSize()
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(options) { option in
                    Text(name(option)).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}
