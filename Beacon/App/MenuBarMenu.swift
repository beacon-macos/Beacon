import AppKit
import SwiftUI

/// The menu behind Beacon's icon in the menu bar.
struct MenuBarMenu: View {
    let shortcuts: ShortcutSettings
    let onOpenLauncher: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        openButton
        Divider()
        Button("Settings…", action: onOpenSettings)
        Button("Quit") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: [.command])
    }

    /// Menus cannot show a double tap as a key equivalent, so it appears as a badge instead.
    @ViewBuilder
    private var openButton: some View {
        if let menuShortcut = shortcuts.shortcut.menuShortcut {
            Button("Open Beacon", action: onOpenLauncher)
                .keyboardShortcut(menuShortcut)
        } else {
            Button("Open Beacon", action: onOpenLauncher)
                .badge(Text(shortcuts.shortcut.displayName))
        }
    }
}
