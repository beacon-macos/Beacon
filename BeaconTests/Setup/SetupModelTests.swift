import AppKit
import Foundation
import Testing
@testable import Beacon

@MainActor
struct SetupModelTests {
    @Test func firstLaunchAsksAndAppliesNothingUntilFinished() throws {
        let fixture = try Fixture(named: #function)
        defer { fixture.cleanUp() }
        let setup = fixture.dependencies.setup
        #expect(setup.isNeeded)
        #expect(!setup.keepsClipboardHistory)
        #expect(!setup.installsUpdatesAutomatically)

        setup.installsUpdatesAutomatically = true
        setup.opensAtLogin = true
        #expect(!fixture.dependencies.loginItem.isEnabled)
        #expect(!fixture.dependencies.updater.automaticallyInstallsUpdates)
        #expect(fixture.relaunched().setup.isNeeded)
    }

    @Test(arguments: [(true, false), (false, true), (true, true), (false, false)])
    func answersAreAppliedAndAskedOnlyOnce(keepsHistory: Bool, installsUpdates: Bool) throws {
        let fixture = try Fixture(named: "\(#function)-\(keepsHistory)-\(installsUpdates)")
        defer { fixture.cleanUp() }
        let setup = fixture.dependencies.setup
        var finishCount = 0
        setup.onFinish = { finishCount += 1 }

        setup.keepsClipboardHistory = keepsHistory
        setup.installsUpdatesAutomatically = installsUpdates
        setup.finish()
        setup.finish()
        #expect(finishCount == 1)
        #expect(!setup.isNeeded)

        let relaunched = fixture.relaunched()
        #expect(!relaunched.setup.isNeeded)
        #expect(relaunched.clipboardHistory.isEnabled == keepsHistory)
        #expect(relaunched.updater.automaticallyInstallsUpdates == installsUpdates)
    }

    @Test(arguments: [true, false])
    func finishingAppliesTheAnswerAboutOpeningAtLogin(opensAtLogin: Bool) throws {
        let fixture = try Fixture(named: "\(#function)-\(opensAtLogin)")
        defer { fixture.cleanUp() }
        fixture.dependencies.setup.opensAtLogin = opensAtLogin
        fixture.dependencies.setup.finish()
        #expect(fixture.dependencies.loginItem.isEnabled == opensAtLogin)
        #expect(fixture.relaunched().loginItem.isEnabled == opensAtLogin)
    }

    @Test func savedHistoryOfAnEarlierVersionIsKeptWithoutAsking() throws {
        let fixture = try Fixture(named: #function)
        defer { fixture.cleanUp() }
        try Data("[]".utf8).write(to: fixture.clipboardStorageURL)

        let updated = fixture.relaunched()
        #expect(!updated.setup.isNeeded)
        updated.setup.finish()
        #expect(updated.clipboardHistory.isEnabled)
        #expect(updated.clipboardHistory.hasSavedHistory)

        try FileManager.default.removeItem(at: fixture.clipboardStorageURL)
        #expect(!fixture.relaunched().setup.isNeeded)
    }

    @Test func earlierUpdateCheckMeansBeaconWasUsedBefore() throws {
        let fixture = try Fixture(named: #function)
        defer { fixture.cleanUp() }
        fixture.defaults.set(Date.now, forKey: "lastUpdateCheckDate")
        #expect(!fixture.relaunched().setup.isNeeded)
    }

    @Test func keyboardAnswersTheQuestions() throws {
        let fixture = try Fixture(named: #function)
        defer { fixture.cleanUp() }
        let setup = fixture.dependencies.setup

        #expect(press(KeyCode.return, in: setup))
        #expect(setup.keepsClipboardHistory)
        press(KeyCode.return, isRepeat: true, in: setup)
        #expect(setup.keepsClipboardHistory)

        press(KeyCode.upArrow, in: setup)
        #expect(setup.selectedControl == .clipboardHistory)
        press(KeyCode.downArrow, in: setup)
        press(KeyCode.return, in: setup)
        #expect(setup.installsUpdatesAutomatically)

        press(KeyCode.downArrow, in: setup)
        press(KeyCode.return, in: setup)
        #expect(setup.opensAtLogin)

        press(KeyCode.downArrow, in: setup)
        press(KeyCode.downArrow, in: setup)
        #expect(setup.selectedControl == .finish)
        #expect(setup.isNeeded)
        press(KeyCode.return, in: setup)
        #expect(!setup.isNeeded)
    }

    @Test func escapeAndCommandWFinishWithTheShownAnswers() throws {
        let keys: [(UInt16, String, NSEvent.ModifierFlags)] = [(KeyCode.escape, "\u{1b}", []), (13, "w", .command)]
        for (keyCode, characters, modifiers) in keys {
            let fixture = try Fixture(named: "\(#function)-\(keyCode)")
            defer { fixture.cleanUp() }
            let setup = fixture.dependencies.setup
            press(keyCode, characters: characters, modifiers: modifiers, in: setup)
            #expect(!setup.isNeeded)
            #expect(!fixture.dependencies.clipboardHistory.isEnabled)
            #expect(!fixture.dependencies.updater.automaticallyInstallsUpdates)
            #expect(!fixture.dependencies.loginItem.isEnabled)
        }
    }

    @Test func otherKeysAreLeftToMacOS() throws {
        let fixture = try Fixture(named: #function)
        defer { fixture.cleanUp() }
        #expect(!press(KeyCode.tab, in: fixture.dependencies.setup))
        #expect(!press(49, in: fixture.dependencies.setup))
        #expect(!press(KeyCode.return, modifiers: .command, in: fixture.dependencies.setup))
    }

    @discardableResult
    private func press(
        _ keyCode: UInt16,
        characters: String = "",
        modifiers: NSEvent.ModifierFlags = [],
        isRepeat: Bool = false,
        in setup: SetupModel
    ) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: isRepeat,
            keyCode: keyCode
        )!
        return setup.handleKeyDown(event)
    }

    @MainActor
    private struct Fixture {
        let defaults: UserDefaults
        let directory: URL
        let loginService = LoginServiceStub()
        let dependencies: AppDependencies

        var clipboardStorageURL: URL {
            directory.appending(path: "ClipboardHistory.json")
        }

        init(named name: String) throws {
            defaults = isolatedDefaults(named: name)
            directory = try temporaryDirectory()
            dependencies = Self.launch(defaults: defaults, directory: directory, loginService: loginService)
        }

        func relaunched() -> AppDependencies {
            Self.launch(defaults: defaults, directory: directory, loginService: loginService)
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: directory)
        }

        private static func launch(defaults: UserDefaults, directory: URL, loginService: LoginService) -> AppDependencies {
            AppDependencies(
                defaults: defaults,
                clipboardDirectory: directory,
                clipboardKeychain: InMemoryClipboardKeychain(),
                extensionsDirectory: directory.appending(path: "Extensions", directoryHint: .isDirectory),
                loginService: loginService
            )
        }
    }
}
