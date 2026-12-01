import Foundation
import HanlinAgentCore
import HanlinHostContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite("Original app agent testing presentation", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct HanlinAgentTestingPresentationTests {
    @Test
    func capturesCurrentDraftAndSavedHistoryWithoutReplacingTheirOriginalDefinitions() throws {
        var current = profile(revision: 3)
        current.instructions = "Current unsaved instructions"
        var first = current
        first.revision = 1
        first.instructions = "Original revision one"
        var second = current
        second.revision = 2
        second.instructions = "Original revision two"
        var history = [first, second]
        let presentation = HanlinAgentTestingPresentation(profile: current, savedProfiles: history)
        let variants = try presentation.snapshot.variants()

        current.name = "Later editor name"
        current.instructions = "Later editor instructions"
        history[0].instructions = "Later history value"
        #expect(variants.map(\.id) == ["draft-r3", "saved-r2", "saved-r1"])
        #expect(variants.map(\.profile) == [presentation.snapshot.profile, second, first])
        #expect(variants[0].profile.instructions == "Current unsaved instructions")
        #expect(presentation.snapshot.savedProfiles == [first, second])
        #expect(presentation.workspace == nil && !presentation.isClosing && !presentation.isClosed)
    }

    @Test
    func comparisonConfigurationTracksDeclaredModelAndRuntimeRatherThanVersionOrInstructions() throws {
        let original = profile()
        let identity = try HanlinAgentTestingAppSnapshot.configurationID(for: original)
        var newVersion = original
        newVersion.revision += 1
        newVersion.name = "New visible title"
        newVersion.instructions = "New tested behavior"
        newVersion.presentationProfileID = "research"
        newVersion.presentationProfileVersion = 1
        #expect(try HanlinAgentTestingAppSnapshot.configurationID(for: newVersion) == identity)

        newVersion.runtime.temperature = 0.37
        #expect(try HanlinAgentTestingAppSnapshot.configurationID(for: newVersion) != identity)
        newVersion.runtime = original.runtime
        newVersion.model = .init(provider: original.model.provider, modelID: "another-original-model")
        #expect(try HanlinAgentTestingAppSnapshot.configurationID(for: newVersion) != identity)
        newVersion.model = original.model
        newVersion.runtime.fallbackModel = .init(provider: "another-provider", modelID: "fallback")
        #expect(try HanlinAgentTestingAppSnapshot.configurationID(for: newVersion) != identity)
    }

    @Test
    func invalidOriginalProfilesAndForeignOrConflictingHistoryAreNotAdmitted() throws {
        var invalid = profile()
        invalid.name = " "
        do {
            _ = try HanlinAgentTestingAppSnapshot(profile: invalid, savedProfiles: []).variants()
            Issue.record("An invalid original profile bypassed original validation.")
        } catch { #expect(error is HanlinAgentProfileError) }

        let current = profile(revision: 2)
        var foreign = current
        foreign.id = UUID()
        foreign.revision = 1
        do {
            _ = try HanlinAgentTestingAppSnapshot(profile: current, savedProfiles: [foreign]).variants()
            Issue.record("Another agent was described as this agent's saved history.")
        } catch { #expect((error as? HanlinAgentProfileError) == .identityMismatch) }
        var saved = current
        saved.revision = 1
        do {
            _ = try HanlinAgentTestingAppSnapshot(profile: current, savedProfiles: [saved, saved]).variants()
            Issue.record("Conflicting saved revisions produced duplicate variant identities.")
        } catch { #expect((error as? HanlinAgentProfileError) == .revisionConflict) }
    }

    @Test
    func evidenceUsesExplicitAppBuildFactsAndTheOriginalFixtureFlag() throws {
        let simulatorModel = try environment(simulator: true, fixture: false)
        let simulatorFixture = try environment(simulator: true, fixture: true)
        let physicalModel = try environment(simulator: false, fixture: false)
        #expect(simulatorModel.evidence.kind == .realModel)
        #expect(simulatorFixture.evidence.kind == .fixture)
        #expect(physicalModel.evidence.kind == .realModel)
        #expect(physicalModel.evidence.kind != .nativeEffect && physicalModel.evidence.kind != .physicalDevice)
        #expect(simulatorModel.evidence.sourceRevision
            == "app-build:hanlin.presentation.tests;version=1.2.3;build=47")
        #expect(simulatorFixture.evidence.sourceRevision == simulatorModel.evidence.sourceRevision)
        #expect(simulatorModel.evidence.evidenceReferences.contains(simulatorModel.buildIdentity))
        #expect(simulatorModel.evidence.environmentDescription.contains("simulator=true"))
        #expect(physicalModel.evidence.environmentDescription.contains("simulator=false"))
        #expect(simulatorFixture.evidence.environmentDescription.contains("original-acceptance-fixture"))
    }

    @Test(arguments: ["bundle", "version", "build", "runtime"])
    func missingAppBuildFactsNeverBecomeAnInventedSourceRevision(missing: String) {
        do {
            _ = try HanlinAgentTestingAppEnvironment(
                bundleIdentifier: missing == "bundle" ? nil : "hanlin.presentation.tests",
                version: missing == "version" ? "" : "1.2.3",
                build: missing == "build" ? nil : "47",
                platform: "iOS",
                operatingSystem: missing == "runtime" ? "" : "Declared test runtime",
                isSimulator: true, usesAcceptanceFixture: true
            )
            Issue.record("Missing observed build/runtime facts were silently replaced.")
        } catch { #expect(error is HanlinAgentTestingAppEnvironmentError) }
    }

    @Test
    func closingBeforeMountRetiresThePresentationWithoutCreatingAWorkspace() async throws {
        let container = try originalContainer()
        let presentation = HanlinAgentTestingPresentation(profile: profile(), savedProfiles: [])
        let close = presentation.close()
        #expect(presentation.isClosing && !presentation.isClosed)
        presentation.prepare(in: container.mainContext)
        #expect(presentation.workspace == nil)
        await close.value
        presentation.prepare(in: container.mainContext)
        #expect(presentation.workspace == nil && presentation.isClosed)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 0)
    }

    @Test
    func mountingUsesOriginalPreparationWithoutAllocatingARunAndPreservesBlockedReportsOnClose() async throws {
        let container = try originalContainer()
        let unrelated = ChatRecords(name: "Unrelated original conversation", type: "chat")
        container.mainContext.insert(unrelated)
        let model = AllModels(name: "unconfigured-model", displayName: "Original unavailable model",
            position: 0, company: "PRESENTATION_UNCONFIGURED", supportsTextGen: true)
        container.mainContext.insert(model)
        try container.mainContext.save()
        let current = profile(revision: 2)
        var old = current
        old.revision = 1
        let presentation = HanlinAgentTestingPresentation(profile: current, savedProfiles: [old])
        presentation.prepare(in: container.mainContext)
        let workspace = try #require(presentation.workspace)
        #expect(workspace.phase == .idle && workspace.reports.isEmpty && workspace.suite.cases.isEmpty)
        #expect(workspace.selectedVariantIDs == ["draft-r2"])
        #expect(workspace.variants.map(\.profile) == [current, old])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
        #expect(unrelated.agentSDKRecordData == nil)

        // The real app factory must retain its current credential/admission failure.
        // This is an original unavailable account, not a substitute successful Host.
        workspace.suite.cases = [.init(name: "Actual unavailable row", prompt: "Use the original preparation")]
        await (try workspace.start()).value
        let report = try #require(workspace.reports.first)
        #expect(report.observations.isEmpty && report.unpreparedObservations?.first?.status == .blocked)
        #expect(!report.allDeterministicAssertionsPassed)
        let firstClose = presentation.close()
        let repeatedClose = presentation.close()
        #expect(presentation.isClosing)
        await firstClose.value
        await repeatedClose.value
        #expect(presentation.isClosed && workspace.reports == [report])
        let rows = try container.mainContext.fetch(FetchDescriptor<ChatRecords>())
        #expect(rows.count == 1 && rows[0] === unrelated && unrelated.agentSDKRecordData == nil)
    }

    @Test
    func immediateWholeSheetCloseCancelsBeforeOriginalPreparationAndWaitsForItsReport() async throws {
        let container = try originalContainer()
        let presentation = HanlinAgentTestingPresentation(profile: profile(), savedProfiles: [])
        presentation.prepare(in: container.mainContext)
        let workspace = try #require(presentation.workspace)
        workspace.suite.cases = [.init(name: "Cancelled before preparation", prompt: "Do not start")]
        let operation = try workspace.start()
        // No suspension between Run and Close: stop must be requested synchronously.
        let close = presentation.close()
        #expect(presentation.isClosing && !presentation.isClosed && workspace.isBusy)
        #expect(workspace.phase == .stopping)
        await close.value
        await operation.value
        let report = try #require(workspace.reports.first)
        #expect(presentation.isClosed && !workspace.isBusy)
        #expect(report.observations.isEmpty)
        #expect(report.unpreparedObservations?.map(\.status) == [.notRun])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 0)
    }

    @Test
    func replacingTheOriginalContextRetiresOnlyTheCapturedWorkspace() async throws {
        let original = try originalContainer()
        let replacement = try originalContainer()
        let presentation = HanlinAgentTestingPresentation(profile: profile(), savedProfiles: [])
        presentation.prepare(in: original.mainContext)
        let captured = try #require(presentation.workspace)
        presentation.prepare(in: replacement.mainContext)
        #expect(presentation.isClosing && presentation.workspace === captured)
        await presentation.close().value
        presentation.prepare(in: replacement.mainContext)
        #expect(presentation.isClosed && presentation.workspace === captured)
        #expect(try original.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 0)
        #expect(try replacement.mainContext.fetchCount(FetchDescriptor<ChatRecords>()) == 0)
    }

    private func profile(revision: Int = 1) -> HanlinAgentProfile {
        .init(revision: revision, name: "Original captured agent",
              model: .init(provider: "PRESENTATION_UNCONFIGURED", modelID: "unconfigured-model"),
              defaultToolExposure: .disabled)
    }

    private func environment(simulator: Bool, fixture: Bool) throws -> HanlinAgentTestingAppEnvironment {
        try .init(bundleIdentifier: "hanlin.presentation.tests", version: "1.2.3", build: "47",
                  platform: "iOS", operatingSystem: "Declared test runtime",
                  isSimulator: simulator, usesAcceptanceFixture: fixture)
    }

    private func originalContainer() throws -> ModelContainer {
        try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
}
