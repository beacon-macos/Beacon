import SwiftUI

@main
enum Main {
    static func main() {
        let keychain = SystemClipboardKeychain(service: AppDependencies.clipboardKeychainService)
        guard !ClipboardKeyHandover.receiveIfRequested(keychain: keychain) else { return }
        BeaconApp.main()
    }
}

struct BeaconApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Beacon", systemImage: "sparkle.magnifyingglass") {
            MenuBarMenu(
                shortcuts: appDelegate.shortcuts,
                onOpenLauncher: appDelegate.showLauncher,
                onOpenSettings: appDelegate.showSettings
            )
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    appDelegate.showSettings()
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}
