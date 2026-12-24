import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var model: LauncherModel
    let onClose: () -> Void

    private var scheme: ColorScheme {
        model.resolvedColorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            BeaconRule(scheme: scheme)
            ScrollView {
                settings
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: 640)
        .frame(maxHeight: maximumHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.beaconCanvas(scheme))
        .overlay {
            Rectangle()
                .strokeBorder(Color.beaconBorder(scheme))
                .allowsHitTesting(false)
        }
        .background(WindowAppearance(appearance: model.theme.appearance))
        .animation(.easeInOut(duration: 0.25), value: scheme)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSection(title: "General") {
                VStack(alignment: .leading, spacing: 0) {
                    settingRow(
                        title: "Appearance",
                        detail: "Choose how Beacon looks, or follow the system setting."
                    ) {
                        ThemePicker(
                            theme: Binding(
                                get: { model.theme },
                                set: { newTheme in
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        model.updateTheme(newTheme)
                                    }
                                }
                            ),
                            scheme: scheme
                        )
                        .accessibilityIdentifier("themePicker")
                    }

                    BeaconRule(scheme: scheme)

                    settingRow(
                        title: "Open shortcut",
                        detail: "Show or hide Beacon from anywhere in macOS. Click the field, then press a key combination or double-tap a modifier."
                    ) {
                        VStack(alignment: .trailing, spacing: 6) {
                            ShortcutRecorder(shortcut: model.shortcut) { shortcut in
                                model.updateShortcut(shortcut)
                            }
                            .frame(width: 190, height: 28)
                            .accessibilityIdentifier("shortcutRecorder")

                            Button {
                                model.resetShortcut()
                            } label: {
                                Text("Reset to default")
                            }
                            .buttonStyle(BeaconButtonStyle(scheme: scheme))
                            .disabled(model.shortcut == .default)
                        }
                    }

                    if let error = model.shortcutRegistrationError {
                        BeaconErrorMessage(message: error, scheme: scheme)
                            .padding(.bottom, 14)
                    }
                }
            }

            settingsSection(title: "Extensions") {
                settingRow(
                    title: "Manage extensions",
                    detail: "Browse, install, update, and remove extensions in the launcher."
                ) {
                    Button("Manage Extensions") {
                        model.presentExtensions()
                    }
                    .buttonStyle(BeaconButtonStyle(scheme: scheme))
                    .accessibilityIdentifier("manageExtensionsButton")
                }
            }

            settingsSection(title: "Clipboard") {
                settingRow(
                    title: "Clipboard history",
                    detail: "Keep the last \(ClipboardHistory.maximumEntryCount) texts you copy on this Mac to find them in the launcher. Passwords that apps mark as private are never saved, and turning this off deletes the history."
                ) {
                    VStack(alignment: .trailing, spacing: 6) {
                        Toggle("Clipboard history", isOn: Bindable(clipboardHistory).isEnabled)
                            .labelsHidden()
                            .toggleStyle(BeaconToggleStyle(scheme: scheme))
                            .accessibilityIdentifier("clipboardHistoryToggle")

                        Button {
                            clipboardHistory.clear()
                        } label: {
                            Text("Clear history")
                        }
                        .buttonStyle(BeaconButtonStyle(scheme: scheme))
                        .disabled(clipboardHistory.entries.isEmpty)
                        .accessibilityIdentifier("clearClipboardHistoryButton")
                    }
                }
            }

            settingsSection(title: "Updates") {
                VStack(alignment: .leading, spacing: 0) {
                    settingRow(
                        title: "Install updates automatically",
                        detail: "Download new versions from GitHub and relaunch Beacon while you aren’t using it. When this is off, a new version appears as the last result in the launcher."
                    ) {
                        Toggle("Install updates automatically", isOn: Bindable(updater).automaticallyInstallsUpdates)
                            .labelsHidden()
                            .toggleStyle(BeaconToggleStyle(scheme: scheme))
                            .accessibilityIdentifier("automaticUpdatesToggle")
                    }

                    BeaconRule(scheme: scheme)

                    settingRow(title: updateStatusTitle, detail: updateStatusDetail) {
                        if updater.isChecking || [.downloading, .installed].contains(updater.phase) {
                            ProgressView()
                                .controlSize(.small)
                        } else if updater.release != nil {
                            Button(updater.canInstallUpdate ? "Update Now" : "Download") {
                                model.installUpdate()
                            }
                            .buttonStyle(BeaconButtonStyle(scheme: scheme))
                            .accessibilityIdentifier("installUpdateButton")
                        } else {
                            Button("Check Now") {
                                Task { await updater.checkForUpdates() }
                            }
                            .buttonStyle(BeaconButtonStyle(scheme: scheme))
                            .accessibilityIdentifier("checkForUpdatesButton")
                        }
                    }
                }
            }

            settingsSection(title: "Keyboard") {
                VStack(spacing: 0) {
                    ForEach(Array(keyboardHints.enumerated()), id: \.offset) { index, hint in
                        if index > 0 {
                            BeaconRule(scheme: scheme)
                        }
                        HStack {
                            Text(hint.action)
                                .font(.beacon(12))
                                .foregroundStyle(Color.beaconInk(scheme))
                            Spacer()
                            HStack(spacing: 4) {
                                ForEach(hint.keys, id: \.self) { key in
                                    KeyCap(key: key, scheme: scheme)
                                }
                            }
                        }
                        .padding(.vertical, 7)
                    }
                }
            }
        }
        .padding(24)
        .accessibilityIdentifier("settingsView")
    }

    /// Leaves a margin so the window never extends past the screen.
    private var maximumHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) - 80
    }

    private var titleBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.beaconAccent(scheme))
                .accessibilityHidden(true)
            Text("settings")
                .font(.beacon(13, weight: .semibold))
                .foregroundStyle(Color.beaconInk(scheme))
            Text("v\(appVersion)")
                .font(.beacon(11))
                .foregroundStyle(Color.beaconMuted(scheme))
                .accessibilityLabel("Version \(appVersion)")
            Spacer()
            CloseButton(scheme: scheme) { onClose() }
        }
        .padding(.leading, 24)
        .frame(height: 44)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }

    private var clipboardHistory: ClipboardHistory {
        model.clipboardHistory
    }

    private var updater: Updater {
        model.updater
    }

    private var updateStatusTitle: String {
        guard let release = updater.release else { return "Check for updates" }
        return "Beacon \(release.version) is available"
    }

    private var updateStatusDetail: String {
        if updater.release != nil {
            switch updater.phase {
            case .idle where updater.canInstallUpdate:
                return "Update now to relaunch Beacon with the new version."
            case .idle:
                return "Beacon can’t replace itself where it is installed, so download the new version from GitHub."
            case .downloading:
                return "Downloading the update…"
            case .ready:
                return "The update is downloaded and installs when Beacon relaunches."
            case .installed:
                return "Relaunching Beacon…"
            case .failed(let message):
                return "Couldn’t install the update. \(message)"
            }
        }
        if updater.isChecking { return "Checking for a newer version…" }
        if let message = updater.checkErrorMessage { return "Couldn’t check for updates. \(message)" }
        if let lastCheckDate = updater.lastCheckDate {
            return "Beacon is up to date. Last checked \(lastCheckDate.formatted(.relative(presentation: .named)))."
        }
        return "Beacon looks for new versions on GitHub every few hours."
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    private var keyboardHints: [(action: String, keys: [String])] {
        [
            ("Open selection", ["↩"]),
            ("Move selection", ["↑", "↓"]),
            ("Add or remove favorite", ["⌘", "K"]),
            ("Rearrange favorites", ["⌥", "↑", "↓"]),
            ("Go back or close Beacon", ["esc"])
        ]
    }

    private func settingsSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(title.lowercased())
                    .font(.beacon(11.5, weight: .semibold))
                    .foregroundStyle(Color.beaconAccent(scheme))
                    .accessibilityAddTraits(.isHeader)
                BeaconRule(scheme: scheme)
            }

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func settingRow<Content: View>(
        title: String,
        detail: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.beacon(12.5, weight: .medium))
                    .foregroundStyle(Color.beaconInk(scheme))
                Text(detail)
                    .font(.beacon(11))
                    .foregroundStyle(Color.beaconMuted(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            content()
        }
        .padding(.vertical, 14)
    }
}

private struct CloseButton: View {
    @State private var isHovered = false
    let scheme: ColorScheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isHovered ? Color.beaconInk(scheme) : Color.beaconMuted(scheme))
                .frame(width: 44, height: 44)
                .background(isHovered ? Color.beaconSelection(scheme) : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Close")
        .accessibilityLabel("Close")
        .accessibilityIdentifier("closeSettingsButton")
    }
}

private struct ThemePicker: View {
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

/// Applies the chosen theme to the window, so AppKit views such as the shortcut recorder follow it.
private struct WindowAppearance: NSViewRepresentable {
    let appearance: NSAppearance?

    func makeNSView(context: Context) -> WindowAppearanceView {
        WindowAppearanceView()
    }

    func updateNSView(_ view: WindowAppearanceView, context: Context) {
        view.windowAppearance = appearance
    }
}

private final class WindowAppearanceView: NSView {
    var windowAppearance: NSAppearance? {
        didSet { window?.appearance = windowAppearance }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.appearance = windowAppearance
    }
}

private struct ShortcutRecorder: NSViewRepresentable {
    let shortcut: KeyboardShortcut
    let onChange: (KeyboardShortcut) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderView {
        let view = ShortcutRecorderView()
        view.shortcut = shortcut
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        view.shortcut = shortcut
        view.onChange = onChange
        view.needsDisplay = true
    }
}

final class ShortcutRecorderView: NSView {
    var shortcut = KeyboardShortcut.default
    var onChange: ((KeyboardShortcut) -> Void)?
    private(set) var isRecording = false
    private var doubleModifierDetectors = Dictionary(
        uniqueKeysWithValues: KeyboardShortcut.DoubleTapModifier.allCases.map {
            ($0, DoubleModifierPressDetector())
        }
    )

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isRecording = true
        resetDoubleModifierDetectors()
        needsDisplay = true
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        resetDoubleModifierDetectors()
        needsDisplay = true
        return super.resignFirstResponder()
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else {
            super.flagsChanged(with: event)
            return
        }

        let deviceFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let relevantModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift, .function]
        var detectedModifier: KeyboardShortcut.DoubleTapModifier?

        for modifier in KeyboardShortcut.DoubleTapModifier.allCases {
            var detector = doubleModifierDetectors[modifier] ?? DoubleModifierPressDetector()
            var otherModifiers = deviceFlags.intersection(relevantModifiers)
            otherModifiers.remove(modifier.eventFlag)
            if detector.flagsChanged(
                modifierIsPressed: deviceFlags.contains(modifier.eventFlag),
                hasOtherModifiers: !otherModifiers.isEmpty,
                timestamp: event.timestamp
            ) {
                detectedModifier = modifier
            }
            doubleModifierDetectors[modifier] = detector
        }
        guard let detectedModifier else { return }

        let newShortcut = KeyboardShortcut.doubleTap(detectedModifier)
        shortcut = newShortcut
        isRecording = false
        onChange?(newShortcut)
        window?.makeFirstResponder(nil)
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 53 {
            isRecording = false
            window?.makeFirstResponder(nil)
            needsDisplay = true
            return
        }

        resetDoubleModifierDetectors()
        let newShortcut = KeyboardShortcut(event: event)
        guard newShortcut.modifiers != 0 else {
            NSSound.beep()
            return
        }
        shortcut = newShortcut
        isRecording = false
        onChange?(newShortcut)
        window?.makeFirstResponder(nil)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let fillColor = isRecording ? BeaconColor.selection : BeaconColor.canvas
        fillColor.dynamicNSColor.setFill()
        bounds.fill()
        let path = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        let strokeColor = isRecording ? BeaconColor.accent : BeaconColor.border
        strokeColor.dynamicNSColor.setStroke()
        path.lineWidth = 1
        path.stroke()

        let text = isRecording ? "Type shortcut…" : shortcut.displayName
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: (isRecording ? BeaconColor.muted : BeaconColor.ink).dynamicNSColor,
            .paragraphStyle: style
        ]
        let height = (text as NSString).size(withAttributes: attributes).height
        (text as NSString).draw(
            in: NSRect(x: 8, y: (bounds.height - height) / 2, width: bounds.width - 16, height: height),
            withAttributes: attributes
        )
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    private func resetDoubleModifierDetectors() {
        for modifier in KeyboardShortcut.DoubleTapModifier.allCases {
            var detector = doubleModifierDetectors[modifier] ?? DoubleModifierPressDetector()
            detector.reset()
            doubleModifierDetectors[modifier] = detector
        }
    }
}

#Preview {
    SettingsView(model: LauncherModel.preview) {}
}
