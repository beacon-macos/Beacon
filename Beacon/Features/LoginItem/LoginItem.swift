import AppKit
import Observation
import ServiceManagement

@MainActor
protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

@MainActor
@Observable
final class LoginItem {
    private(set) var isEnabled = false
    private(set) var errorMessage: String?

    private let service: LoginService

    init(service: LoginService) {
        self.service = service
        refresh()
    }

    func refresh() {
        isEnabled = service.status == .enabled
        if isEnabled {
            errorMessage = nil
        }
    }

    func setEnabled(_ shouldBeEnabled: Bool) {
        guard shouldBeEnabled != isEnabled else { return }
        errorMessage = nil
        do {
            if shouldBeEnabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            errorMessage = "Couldn’t change whether Beacon opens at login. \(error.localizedDescription)"
        }
        refresh()
        if isEnabled == shouldBeEnabled {
            errorMessage = nil
        } else if service.status == .requiresApproval {
            errorMessage = "macOS keeps Beacon from opening at login. "
                + "Allow it in System Settings under General › Login Items & Extensions."
        }
    }

    /// Only valid until `applicationDidFinishLaunching` returns.
    static var didOpenBeacon: Bool {
        NSAppleEventManager.shared().currentAppleEvent.map(isLoginEvent) ?? false
    }

    static func isLoginEvent(_ event: NSAppleEventDescriptor) -> Bool {
        event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
