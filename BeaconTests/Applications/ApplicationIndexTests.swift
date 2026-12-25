import AppKit
import Synchronization
import Testing
@testable import Beacon

struct ApplicationIndexTests {
    @Test @MainActor func loadedApplicationsCanBeSearchedAndOpened() async throws {
        let notes = URL(filePath: "/Applications/Notes.app")
        let workspace = WorkspaceSpy()
        let applications = ApplicationIndex(
            discoverApplications: { [InstalledApplication(url: notes)] },
            loadIcon: { _ in NSImage() }
        )
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            applications: applications,
            workspace: workspace
        )
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }

        applications.refresh()
        #expect(applications.isIndexing)
        try await waitUntil { applications.applications.first?.icon != nil }
        #expect(!applications.isIndexing)

        model.query = "notes"
        #expect(model.results.first?.title == "Notes")
        #expect(model.results.first?.icon != nil)
        model.runSelected()
        #expect(workspace.openedApplications == [notes])
        #expect(dismissalCount == 1)
    }

    @Test @MainActor func applicationsAreSearchableBeforeTheirIconsLoad() async throws {
        let iconGate = DispatchSemaphore(value: 0)
        let applications = ApplicationIndex(
            discoverApplications: { [InstalledApplication(url: URL(filePath: "/Applications/Notes.app"))] },
            loadIcon: { _ in
                iconGate.wait()
                return NSImage()
            }
        )
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), applications: applications)
        model.query = "notes"

        applications.refresh()
        try await waitUntil { model.results.first?.title == "Notes" }
        #expect(model.results.first?.icon == nil)

        iconGate.signal()
        try await waitUntil { model.results.first?.icon != nil }
    }

    @Test @MainActor func presentingTheLauncherFindsInstalledAndRemovedApplications() async throws {
        let notes = InstalledApplication(url: URL(filePath: "/Applications/Notes.app"))
        let zed = InstalledApplication(url: URL(filePath: "/Applications/Zed.app"))
        let installed = Mutex([notes])
        let applications = ApplicationIndex(
            discoverApplications: { installed.withLock { $0 } },
            loadIcon: { _ in NSImage() }
        )
        let model = LauncherModel(defaults: isolatedDefaults(named: #function), applications: applications)
        model.prepareForPresentation()
        try await waitUntil { applications.applications.first?.icon != nil }

        installed.withLock { $0 = [zed] }
        try await waitUntil {
            model.prepareForPresentation()
            return applications.applications.map(\.name) == ["Zed"]
        }
        model.query = "zed"
        #expect(model.results.first?.title == "Zed")
    }

    @Test @MainActor func refreshLoadsOnlyTheIconsOfUpdatedApplications() async throws {
        let notes = InstalledApplication(url: URL(filePath: "/Applications/Notes.app"), modificationDate: .distantPast)
        let zed = InstalledApplication(url: URL(filePath: "/Applications/Zed.app"), modificationDate: .distantPast)
        let updatedZed = InstalledApplication(url: zed.url, modificationDate: .now)
        let installed = Mutex([notes, zed])
        let loadedIcons = Mutex<[URL]>([])
        let applications = ApplicationIndex(
            discoverApplications: { installed.withLock { $0 } },
            loadIcon: { url in
                loadedIcons.withLock { $0.append(url) }
                return NSImage()
            }
        )
        applications.refresh()
        try await waitUntil { applications.applications.count == 2 && applications.applications.allSatisfy { $0.icon != nil } }
        #expect(Set(loadedIcons.withLock { $0 }) == [notes.url, zed.url])

        installed.withLock { $0 = [notes, updatedZed] }
        try await waitUntil {
            applications.refresh()
            return applications.applications.last?.modificationDate == updatedZed.modificationDate
        }
        try await waitUntil { loadedIcons.withLock { $0.count } == 3 }
        #expect(loadedIcons.withLock { $0.last } == zed.url)
    }
}

struct ApplicationDiscoveryTests {
    @Test func findsHiddenLinksButNotDotFiles() throws {
        let folder = try temporaryDirectory()
        let target = try temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: target)
        }
        // Safari is a link with the hidden flag in /Applications.
        let safari = folder.appending(path: "Safari.app")
        try FileManager.default.createSymbolicLink(at: safari, withDestinationURL: target)
        #expect(lchflags(safari.path, UInt32(UF_HIDDEN)) == 0)
        for path in ["Notes.app/Contents/Helper.app", "Tools/Terminal.app", ".Updating.app", ".Trash/Old.app"] {
            try FileManager.default.createDirectory(
                at: folder.appending(path: path, directoryHint: .isDirectory),
                withIntermediateDirectories: true
            )
        }

        #expect(ApplicationDiscovery.applications(in: [folder]).map(\.name) == ["Notes", "Safari", "Terminal"])
    }

    @Test func findsFinderAndTheUtilitiesOfMacOS() throws {
        let applications = ApplicationDiscovery.installedApplications()
        let finder = try #require(applications.first { $0.name == "Finder" })
        #expect(finder.id == "/System/Library/CoreServices/Finder.app")
        #expect(!ApplicationResults.canMoveToTrash(finder.url))
        #expect(applications.contains { $0.name == "Archive Utility" })
    }

    @Test func dotFilesDoNotHideTheFoldersNextToThem() throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let chromeApps = folder.appending(path: "Chrome Apps.localized", directoryHint: .isDirectory)
        let names = ["Docs", "Drive", "Gmail", "Sheets", "Slides", "YouTube"]
        for name in names {
            try FileManager.default.createDirectory(
                at: chromeApps.appending(path: "\(name).app", directoryHint: .isDirectory),
                withIntermediateDirectories: true
            )
        }
        for name in [".DS_Store", ".localized"] {
            try Data().write(to: folder.appending(path: name))
        }

        #expect(ApplicationDiscovery.applications(in: [folder]).map(\.name) == names)
    }

    @Test func iconsAreDrawnAtTheSizeOfARow() throws {
        let icon = ApplicationIcon.load(for: URL(filePath: "/System/Applications/Calculator.app"))
        #expect(icon.size == NSSize(width: 20, height: 20))
        #expect(icon.representations.map(\.pixelsWide) == [40])
    }
}
