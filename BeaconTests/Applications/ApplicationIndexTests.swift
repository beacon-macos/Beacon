import Foundation
import Testing
@testable import Beacon

struct ApplicationIndexTests {
    @Test func detectsNewPathsOnly() {
        let calculator = URL(filePath: "/Applications/Calculator.app")
        let notes = URL(filePath: "/Applications/Notes.app")
        let indexedPaths = Set([calculator.standardizedFileURL.path])

        #expect(!ApplicationDiscovery.containsNewApplication(in: [calculator], indexedPaths: indexedPaths))
        #expect(ApplicationDiscovery.containsNewApplication(in: [calculator, notes], indexedPaths: indexedPaths))
        #expect(!ApplicationDiscovery.containsNewApplication(in: [], indexedPaths: indexedPaths))
    }

    @Test @MainActor func loadedApplicationsCanBeSearchedAndOpened() async throws {
        let notes = URL(filePath: "/Applications/Notes.app")
        let workspace = WorkspaceSpy()
        let applications = ApplicationIndex(workspace: workspace, discoverApplications: { [notes] })
        let model = LauncherModel(
            defaults: isolatedDefaults(named: #function),
            applications: applications,
            workspace: workspace
        )
        var dismissalCount = 0
        model.onDismiss = { dismissalCount += 1 }

        applications.load()
        #expect(applications.isIndexing)
        try await waitUntil { !applications.isIndexing }

        model.query = "notes"
        #expect(model.results.first?.title == "Notes")
        model.runSelected()
        #expect(workspace.openedApplications == [notes])
        #expect(dismissalCount == 1)
    }
}
