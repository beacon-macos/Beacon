import SwiftUI

struct SetupView: View {
    @Bindable var model: SetupModel
    let appearance: AppearanceSettings

    private var scheme: ColorScheme {
        appearance.colorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            BeaconRule(scheme: scheme)
            questions
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
            BeaconRule(scheme: scheme)
            footer
        }
        .frame(width: 560)
        .fixedSize()
        .windowStyle(appearance)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setupView")
    }

    private var titleBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .accessibilityHidden(true)
            Text("welcome to beacon")
                .font(.beacon(13, weight: .semibold))
                .foregroundStyle(Color.beaconInk(scheme))
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(height: 44)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 0) {
            question(
                .clipboardHistory,
                title: "Keep a clipboard history?",
                detail: "Beacon saves the last \(ClipboardHistory.maximumEntryCount) texts and images you copy, encrypted on this Mac, so you can find them in the launcher. Passwords that apps mark as private are never saved.",
                toggleTitle: "Keep a clipboard history",
                isOn: $model.keepsClipboardHistory,
                identifier: "setupClipboardHistoryToggle"
            )
            BeaconRule(scheme: scheme)
            question(
                .automaticUpdates,
                title: "Install updates automatically?",
                detail: "Beacon downloads new versions from GitHub and relaunches while you aren’t using it. When this is off, a new version appears as the last result in the launcher.",
                toggleTitle: "Install updates automatically",
                isOn: $model.installsUpdatesAutomatically,
                identifier: "setupAutomaticUpdatesToggle"
            )
            BeaconRule(scheme: scheme)
            question(
                .openAtLogin,
                title: "Open at login?",
                detail: "Beacon starts in the menu bar when you log in to your Mac, so its shortcut always works.",
                toggleTitle: "Open at login",
                isOn: $model.opensAtLogin,
                identifier: "setupOpenAtLoginToggle"
            )
            BeaconRule(scheme: scheme)
            finishRow
        }
    }

    private func question(
        _ control: SetupControl,
        title: String,
        detail: String,
        toggleTitle: String,
        isOn: Binding<Bool>,
        identifier: String
    ) -> some View {
        SettingsRow(title: title, detail: detail, scheme: scheme) {
            Toggle(toggleTitle, isOn: isOn)
                .labelsHidden()
                .toggleStyle(BeaconToggleStyle(scheme: scheme))
                .accessibilityIdentifier(identifier)
                .selectionOutline(isSelected: model.selectedControl == control, scheme: scheme)
        }
    }

    private var finishRow: some View {
        HStack {
            Text("You can change these later in Beacon Settings.")
                .font(.beacon(11))
                .foregroundStyle(Color.beaconMuted(scheme))
            Spacer()
            Button("Start using Beacon", action: model.finish)
                .buttonStyle(BeaconButtonStyle(isSelected: model.selectedControl == .finish, scheme: scheme))
                .accessibilityAddTraits(model.selectedControl == .finish ? .isSelected : [])
                .accessibilityIdentifier("finishSetupButton")
        }
        .padding(.vertical, 14)
    }

    private var footer: some View {
        HStack(spacing: 18) {
            KeyHint("↑", "↓", action: "move", scheme: scheme)
            KeyHint("↩", action: returnAction, scheme: scheme)
            Spacer()
            KeyHint("esc", action: "close", scheme: scheme)
        }
        .font(.beacon(11))
        .padding(.horizontal, 24)
        .frame(height: 34)
    }

    private var returnAction: String {
        switch model.selectedControl {
        case .clipboardHistory: KeyHint.switchAction(isOn: model.keepsClipboardHistory)
        case .automaticUpdates: KeyHint.switchAction(isOn: model.installsUpdatesAutomatically)
        case .openAtLogin: KeyHint.switchAction(isOn: model.opensAtLogin)
        case .finish: "start"
        }
    }
}

#Preview {
    let dependencies = AppDependencies.preview
    SetupView(model: dependencies.setup, appearance: dependencies.appearance)
}
