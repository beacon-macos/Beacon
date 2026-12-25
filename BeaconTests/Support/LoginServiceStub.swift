import ServiceManagement
@testable import Beacon

@MainActor
final class LoginServiceStub: LoginService {
    var status = SMAppService.Status.notRegistered
    var statusAfterRegistering = SMAppService.Status.enabled
    var error: Error?
    private(set) var changeCount = 0

    nonisolated init() {}

    func register() throws {
        changeCount += 1
        if let error { throw error }
        status = statusAfterRegistering
    }

    func unregister() throws {
        changeCount += 1
        if let error { throw error }
        status = .notRegistered
    }
}
