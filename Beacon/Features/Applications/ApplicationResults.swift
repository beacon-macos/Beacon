import Foundation

extension LauncherResult {
    static func application(_ application: IndexedApplication) -> LauncherResult {
        LauncherResult(
            id: "app:\(application.id)",
            title: application.name,
            subtitle: "Application",
            symbolName: "app",
            tint: .blue,
            icon: application.icon,
            target: .application(application.url)
        )
    }
}
