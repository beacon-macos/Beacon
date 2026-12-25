import SwiftUI

struct ExtensionPermissionsView: View {
    let listing: ExtensionManager.Listing
    let isInstallSelected: Bool
    let applicationName: (String) -> String?
    let scheme: ColorScheme
    let onInstall: () -> Void

    private var permissions: ExtensionPermissions { listing.permissions }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if permissions == ExtensionPermissions() {
                Text("Reads no files and opens only folders.")
                    .font(.beacon(11.5))
                    .foregroundStyle(Color.beaconMuted(scheme))
            }
            section("reads", permissions.read) { path in
                let path = path as NSString
                return (path.lastPathComponent, path.deletingLastPathComponent)
            }
            section("opens in", permissions.applications) { bundleIdentifier in
                applicationName(bundleIdentifier).map { ($0, bundleIdentifier) } ?? (bundleIdentifier, "")
            }
            section("links to", permissions.hosts) { ($0, "") }
            section("sends", permissions.send ? [ExtensionPermissions.sendName] : []) {
                ($0, "to the addresses you enter in its settings")
            }
            if listing.needsApproval {
                confirmation
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().strokeBorder(Color.beaconBorder(scheme)))
        // Lines up with the extension's name, after the icon.
        .padding(.leading, 44)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Permissions of \(listing.name)")
        .accessibilityIdentifier("extensionPermissions")
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 10) {
            BeaconRule(scheme: scheme)
            HStack(spacing: 12) {
                Text("Beacon refuses everything else.")
                    .font(.beacon(11.5))
                    .foregroundStyle(Color.beaconMuted(scheme))
                Spacer()
                Button(listing.isInstalled ? "Allow and Update" : "Allow and Install", action: onInstall)
                    .buttonStyle(BeaconButtonStyle(isSelected: isInstallSelected, scheme: scheme))
                    .accessibilityAddTraits(isInstallSelected ? .isSelected : [])
                    .accessibilityIdentifier("allowExtensionButton")
            }
        }
    }

    @ViewBuilder
    private func section(
        _ title: String,
        _ values: [String],
        describe: @escaping (String) -> (name: String, detail: String)
    ) -> some View {
        if !values.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .frame(width: 64, alignment: .leading)
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(values, id: \.self) { value in
                        let description = describe(value)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(description.name)
                                .foregroundStyle(Color.beaconInk(scheme))
                                .layoutPriority(1)
                            if !description.detail.isEmpty {
                                Text(description.detail)
                                    .foregroundStyle(Color.beaconMuted(scheme))
                                    .truncationMode(.middle)
                            }
                            if listing.addedPermissions.contains(value) {
                                BeaconTag(title: "new", scheme: scheme)
                            }
                        }
                        .lineLimit(1)
                        .help(value)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .font(.beacon(11.5))
        }
    }
}
