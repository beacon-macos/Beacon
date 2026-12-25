import AppKit
import ServiceManagement
import Testing
@testable import Beacon

@MainActor
struct LoginItemTests {
    @Test func turnsOnAndOff() {
        let service = LoginServiceStub()
        let loginItem = LoginItem(service: service)
        #expect(!loginItem.isEnabled)

        loginItem.setEnabled(false)
        #expect(service.changeCount == 0)

        loginItem.setEnabled(true)
        #expect(loginItem.isEnabled)
        #expect(service.status == .enabled)

        loginItem.setEnabled(false)
        #expect(!loginItem.isEnabled)
        #expect(service.status == .notRegistered)
        #expect(loginItem.errorMessage == nil)
    }

    @Test func refreshFollowsSystemSettings() {
        let service = LoginServiceStub()
        service.status = .enabled
        let loginItem = LoginItem(service: service)
        #expect(loginItem.isEnabled)

        service.status = .requiresApproval
        loginItem.refresh()
        #expect(!loginItem.isEnabled)
        #expect(loginItem.errorMessage == nil)
    }

    @Test func explainsHowToAllowBeaconUntilItIsAllowed() throws {
        let service = LoginServiceStub()
        service.statusAfterRegistering = .requiresApproval
        let loginItem = LoginItem(service: service)

        loginItem.setEnabled(true)
        #expect(!loginItem.isEnabled)
        #expect(try #require(loginItem.errorMessage).contains("System Settings"))

        service.status = .enabled
        loginItem.refresh()
        #expect(loginItem.isEnabled)
        #expect(loginItem.errorMessage == nil)
    }

    @Test func failureKeepsTheSettingAndShowsTheReason() throws {
        let service = LoginServiceStub()
        service.error = CocoaError(.fileReadNoPermission)
        let loginItem = LoginItem(service: service)

        loginItem.setEnabled(true)
        #expect(!loginItem.isEnabled)
        #expect(loginItem.errorMessage != nil)
    }

    @Test func recognizesOpeningAtLogin() {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        #expect(!LoginItem.isLoginEvent(event))

        event.setParam(
            NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)),
            forKeyword: AEKeyword(keyAEPropData)
        )
        #expect(LoginItem.isLoginEvent(event))
    }
}
