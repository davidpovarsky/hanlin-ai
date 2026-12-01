import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import HanlinAgentTestingUI

/// These tests exercise the presentation owner against the actual public runner.
/// A held/throwing preparation boundary supplies no Host, store, engine or effects.
@Suite("Agent testing presentation lifetime", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct HanlinAgentTestingWorkspaceTests {
    @Test
    func explicitStartSnapshotsDefinitionsBeforeTheFirstSuspension() async throws {
        let gate = PreparationGate()
        defer { gate.release() }
        let original = suite()
        let versions = [variant("one"), variant("two")]
        var requests: [HanlinAgentTestRunRequest] = []
        let workspace = try workspace(suite: original, variants: versions) { request in
            requests.append(request)
            if requests.count == 1 { await gate.hold() }
            throw HanlinAgentTestingError.preparationFailed
        }
        workspace.repetitions = 2
        #expect(requests.isEmpty && workspace.completedRuns.isEmpty && !workspace.isBusy)
        let operation = try workspace.start(localeIdentifier: "he")
        await gate.waitUntilEntered()
        #expect(workspace.isBusy)
        #expect(workspace.activeRequest?.observationID == requests[0].observationID)

        // Host-side edits cannot mutate the already captured run. The native
        // editor additionally disables these draft controls while it is busy.
        workspace.suite.name = "Changed draft"
        workspace.suite.cases[0].prompt = "Changed prompt"
        workspace.selectedVariantIDs = ["two"]
        workspace.repetitions = 9
        gate.release()
        await operation.value

        let completed = try #require(workspace.completedRuns.first)
        #expect(completed.snapshot.suite == original)
        #expect(completed.snapshot.variants == versions)
        #expect(completed.snapshot.repetitions == 2 && completed.snapshot.localeIdentifier == "he")
        #expect(requests.count == 4)
        #expect(requests.allSatisfy { $0.testCase == original.cases[0] })
        #expect(requests.map(\.variant.id) == ["one", "one", "two", "two"])
        #expect(completed.report.observations.allSatisfy { $0.status == .blocked })
        #expect(workspace.completedObservations == completed.report.observations)
        #expect(workspace.suite.name == "Changed draft" && workspace.repetitions == 9)
        #expect(!workspace.isBusy && workspace.phase == .finished)
    }

    @Test(arguments: [false, true])
    func immediateStopPreventsPreparationWithoutInventingExecutedResults(usesHostPreparation: Bool) async throws {
        var factoryCalls = 0
        let workspace: HanlinAgentTestingWorkspace
        if usesHostPreparation {
            workspace = HanlinAgentTestingWorkspace(suite: suite(), variants: [variant()],
                hostPreparation: .init(namespaceForConversation: { _ in
                    throw HanlinAgentTestingError.sessionMismatch
                }, prepare: { _ in
                    factoryCalls += 1
                    throw HanlinAgentTestingError.preparationFailed
                }))
        } else {
            workspace = try self.workspace { _ in
                factoryCalls += 1
                throw HanlinAgentTestingError.preparationFailed
            }
        }
        workspace.repetitions = 2
        let operation = try workspace.start()
        // No await: the original run task cannot start before this cancellation.
        workspace.stop()
        #expect(workspace.phase == .stopping && workspace.isBusy)
        await operation.value
        let report = try #require(workspace.reports.first)
        #expect(factoryCalls == 0)
        if usesHostPreparation {
            #expect(report.observations.isEmpty)
            #expect(report.unpreparedObservations?.map(\.status) == [.notRun, .notRun])
        } else {
            #expect(report.observations.map(\.status) == [.notRun, .notRun])
            #expect(report.observations.allSatisfy { $0.evidence == nil && $0.usage == nil })
        }
        #expect(workspace.completedRuns[0].rows.map(\.status) == [.notRun, .notRun])
        #expect(!report.allDeterministicAssertionsPassed)
        #expect(workspace.phase == .finished && !workspace.isBusy)
    }

    @Test
    func stopKeepsTheOriginalTaskUntilHeldPreparationActuallyReturns() async throws {
        let gate = PreparationGate()
        defer { gate.release() }
        var calls = 0
        let workspace = try workspace { _ in
            calls += 1
            await gate.hold()
            throw HanlinAgentTestingError.preparationFailed
        }
        workspace.repetitions = 2
        let operation = try workspace.start()
        await gate.waitUntilEntered()
        workspace.stop()
        var joined = false
        let join = Task { @MainActor in
            await workspace.cancelAndWait()
            joined = true
        }
        try await remainsStable {
            workspace.isBusy && workspace.phase == .stopping
                && workspace.reports.isEmpty && !joined
        }
        do {
            _ = try workspace.start()
            Issue.record("A competing run was admitted before the original operation returned.")
        } catch { #expect((error as? HanlinAgentTestingError) == .duplicateRun) }
        do {
            try workspace.replaceSuite(suite(name: "Replacement"))
            Issue.record("Import replaced a suite while the original run was still draining.")
        } catch { #expect((error as? HanlinAgentTestingError) == .duplicateRun) }
        #expect(calls == 1)

        gate.release()
        await operation.value
        await join.value
        let report = try #require(workspace.reports.first)
        #expect(joined && !workspace.isBusy)
        #expect(report.observations.map(\.status) == [.cancelled, .notRun])
        #expect(workspace.completedObservations == report.observations)
        #expect(calls == 1)
    }

    @Test
    func retiredProgressCannotReplaceTheNextRunsOriginalRequest() async throws {
        let first = PreparationGate(), second = PreparationGate()
        defer { first.release(); second.release() }
        let runner = HanlinAgentTestRunner()
        var requests: [HanlinAgentTestRunRequest] = []
        let workspace = try workspace(runner: runner) { request in
            requests.append(request)
            if requests.count == 1 { await first.hold() }
            else { await second.hold() }
            throw HanlinAgentTestingError.preparationFailed
        }
        let firstTask = try workspace.start()
        await first.waitUntilEntered()
        let oldProgress = try #require(runner.onProgress)
        let oldRequest = try #require(requests.first)
        first.release()
        await firstTask.value
        let oldObservation = try #require(workspace.reports.first?.observations.first)

        let secondTask = try workspace.start()
        await second.waitUntilEntered()
        let currentRequest = try #require(requests.last)
        #expect(currentRequest.observationID != oldRequest.observationID)
        oldProgress(.started(oldRequest))
        oldProgress(.completed(oldObservation))
        #expect(workspace.activeRequest?.observationID == currentRequest.observationID)
        #expect(workspace.completedObservations.isEmpty)
        #expect(workspace.completedRuns.count == 1)
        second.release()
        await secondTask.value
        #expect(workspace.completedRuns.count == 2)
        #expect(workspace.completedObservations == workspace.reports[1].observations)
        oldProgress(.started(oldRequest))
        #expect(workspace.activeRequest == nil && !workspace.isBusy)
    }

    @Test
    func invalidImportsAndInvalidCaseEditsLeaveTheDraftAndReportsUntouched() throws {
        let original = suite()
        let workspace = try workspace(suite: original) { _ in
            throw HanlinAgentTestingError.preparationFailed
        }
        let malformed = Data(#"{"name":"Partial","cases":["#.utf8)
        do {
            try workspace.importSuite(data: malformed)
            Issue.record("Malformed suite JSON was accepted.")
        } catch { }
        #expect(workspace.suite == original && workspace.reports.isEmpty)

        var invalid = suite(name: "Do not publish")
        invalid.schemaVersion = HanlinAgentTestSuite.currentSchemaVersion + 1
        do {
            try workspace.importSuite(data: HanlinAgentTestingDocument.encode(invalid))
            Issue.record("An unsupported original schema version replaced the draft.")
        } catch { }
        #expect(workspace.suite == original)

        var changedCase = original.cases[0]
        changedCase.name = "Partial name change"
        changedCase.expectations.outputSchemaJSON = Data(#"{"type":"object""#.utf8)
        do {
            try workspace.saveCase(changedCase)
            Issue.record("An invalid case partially overwrote the original.")
        } catch { }
        #expect(workspace.suite == original && workspace.phase == .idle)
    }

    @Test
    func canonicalSuiteDocumentPreservesIDsSchemaBytesAndOriginalRequirements() throws {
        let rawSchema = Data("{\n \"type\": \"object\", \"properties\": {\"תשובה\": {\"type\": \"string\"}}\n}".utf8)
        let testCase = HanlinAgentTestCase(
            name: "מקרה", prompt: "בדיקה $ x $",
            fixtureInputs: .object(["fixtureID": .string("original-reference")]),
            expectations: .init(outputSchemaJSON: rawSchema, expectedText: "",
                forbiddenRequestedToolNames: ["forbidden_original_tool"],
                requiredEvents: [.finished], artifacts: [.init(mediaType: "text/plain", minimumCount: 2)]),
            reviewCriteria: ["בדיקה ידנית", "Keep the original criterion."]
        )
        let definition = HanlinAgentTestSuite(revision: 4, name: "Original suite", cases: [testCase])
        let document = try HanlinAgentTestingDocument(suite: definition)
        let imported = try HanlinAgentTestingDocument.decodeSuite(document.data)
        #expect(imported == definition)
        #expect(imported.cases[0].expectations.outputSchemaJSON == rawSchema)
        let workspace = try workspace { _ in throw HanlinAgentTestingError.preparationFailed }
        try workspace.importSuite(data: document.data)
        #expect(workspace.suite == definition)
        #expect(workspace.reports.isEmpty && !workspace.isBusy)
    }

    @Test
    func reportExportsCannotBeImportedAsAReplacementSuiteAndComparisonUsesSelectedIDs() async throws {
        let workspace = try workspace { _ in throw HanlinAgentTestingError.preparationFailed }
        await (try workspace.start()).value
        await (try workspace.start()).value
        let reports = workspace.reports
        #expect(reports.count == 2)
        let before = try #require(reports[0].observations.first)
        let after = try #require(reports[1].observations.first)
        let comparison = try #require(workspace.comparison(before: before.id, after: after.id))
        #expect(comparison.before == before.id && comparison.after == after.id)
        #expect(comparison == HanlinAgentTestRunner.compare(before, after))
        #expect(workspace.comparison(before: UUID(), after: after.id) == nil)

        let document = try HanlinAgentTestingDocument(report: reports[0])
        let roundTrip = try JSONDecoder().decode(HanlinAgentTestReport.self, from: document.data)
        #expect(roundTrip == reports[0])
        #expect(roundTrip.observations[0].usage == nil && roundTrip.observations[0].evidence == nil)
        let draft = workspace.suite
        do {
            try workspace.importSuite(data: document.data)
            Issue.record("A report was accepted as a definition or manufactured a completed run.")
        } catch { }
        #expect(workspace.suite == draft && workspace.reports == reports)
    }

    @Test
    func invalidSelectionDoesNotCreateAnOperationOrEraseExistingDraft() throws {
        var calls = 0
        let workspace = try workspace { _ in
            calls += 1
            throw HanlinAgentTestingError.preparationFailed
        }
        let original = workspace.suite
        workspace.repetitions = 0
        do { _ = try workspace.start(); Issue.record("Nonpositive repetition count was accepted.") }
        catch { #expect((error as? HanlinAgentTestingError) == .invalidDefinition) }
        workspace.repetitions = 1
        workspace.selectedVariantIDs = ["not-supplied-by-host"]
        do { _ = try workspace.start(); Issue.record("An unknown version was admitted.") }
        catch { #expect((error as? HanlinAgentTestingError) == .invalidDefinition) }
        #expect(calls == 0 && workspace.phase == .idle && workspace.reports.isEmpty)
        #expect(workspace.suite == original)
    }

    @Test
    func hostPreparationPreservesUnpreparedRowsAndFrozenDefinitionsWithoutInventingSessions() async throws {
        let gate = PreparationGate()
        defer { gate.release() }
        var original = suite()
        original.cases.append(.init(name: "Second original case", prompt: "Second original prompt"))
        let versions = [variant("one"), variant("two")]
        var requests: [HanlinAgentTestHostPreparationRequest] = []
        let workspace = HanlinAgentTestingWorkspace(suite: original, variants: versions,
            hostPreparation: .init(namespaceForConversation: { _ in
                Issue.record("A failing preparation must not admit a Session identity.")
                throw HanlinAgentTestingError.sessionMismatch
            }, prepare: { request in
                requests.append(request)
                if requests.count == 1 { await gate.hold() }
                throw HanlinAgentTestingError.preparationFailed
            }))
        #expect(requests.isEmpty && workspace.reports.isEmpty)
        let operation = try workspace.start(localeIdentifier: "he")
        await gate.waitUntilEntered()
        #expect(workspace.isBusy && workspace.activeRequest == nil)
        workspace.suite.cases.reverse()
        workspace.suite.name = "Later draft"
        workspace.selectedVariantIDs = ["two"]
        workspace.repetitions = 8
        gate.release()
        await operation.value

        let run = try #require(workspace.completedRuns.first)
        let unprepared = try #require(run.report.unpreparedObservations)
        #expect(run.snapshot.suite == original && run.snapshot.variants == versions)
        #expect(requests.count == 4 && unprepared.count == 4)
        #expect(requests.map(\.testCase.id) == [original.cases[0].id, original.cases[1].id,
                                              original.cases[0].id, original.cases[1].id])
        #expect(requests.allSatisfy { $0.localeIdentifier == "he" })
        #expect(run.report.observations.isEmpty && workspace.completedObservations.isEmpty)
        #expect(run.rows.map(\.id) == requests.map(\.observationID))
        #expect(run.rows.map(\.variant.id) == ["one", "one", "two", "two"])
        #expect(run.rows.allSatisfy {
            if case .unprepared(let value) = $0 { return value.status == .blocked }
            return false
        })
        #expect(unprepared.allSatisfy { $0.failureCode == HanlinAgentTestingError.preparationFailed.rawValue })
        #expect(!run.report.allDeterministicAssertionsPassed)
        #expect(workspace.comparison(before: unprepared[0].id, after: unprepared[1].id) == nil)
        let document = try HanlinAgentTestingDocument(report: run.report)
        #expect(try JSONDecoder().decode(HanlinAgentTestReport.self, from: document.data) == run.report)
        #expect(workspace.suite.name == "Later draft" && workspace.repetitions == 8)
    }

    @Test
    func hostPreparationStopJoinsTheOriginalPendingFactoryBeforePublishingRows() async throws {
        let gate = PreparationGate()
        defer { gate.release() }
        var calls = 0
        let workspace = HanlinAgentTestingWorkspace(suite: suite(), variants: [variant()],
            hostPreparation: .init(namespaceForConversation: { _ in
                throw HanlinAgentTestingError.sessionMismatch
            }, prepare: { _ in
                calls += 1
                await gate.hold()
                throw HanlinAgentTestingError.preparationFailed
            }))
        workspace.repetitions = 2
        let operation = try workspace.start()
        await gate.waitUntilEntered()
        workspace.stop()
        var joined = false
        let join = Task { @MainActor in await workspace.cancelAndWait(); joined = true }
        try await remainsStable {
            workspace.isBusy && workspace.phase == .stopping
                && workspace.reports.isEmpty && !joined
        }
        do {
            _ = try workspace.start()
            Issue.record("A new Host preparation replaced an original pending operation.")
        } catch { #expect((error as? HanlinAgentTestingError) == .duplicateRun) }
        gate.release()
        await operation.value
        await join.value
        let run = try #require(workspace.completedRuns.first)
        #expect(calls == 1 && joined && !workspace.isBusy)
        #expect(run.report.observations.isEmpty)
        #expect(run.report.unpreparedObservations?.map(\.status) == [.cancelled, .notRun])
        #expect(run.rows.map(\.status) == [.cancelled, .notRun])
        #expect(!run.report.allDeterministicAssertionsPassed)
    }

    private func suite(name: String = "Presentation suite") -> HanlinAgentTestSuite {
        .init(name: name, cases: [.init(name: "Original case", prompt: "Original prompt")])
    }

    private func variant(_ id: String = "one") -> HanlinAgentTestVariant {
        let profile = HanlinAgentProfile(name: "Immutable profile " + id,
            model: .init(provider: "fixture", modelID: "not-executed"))
        return .init(id: id, profile: profile, configurationID: "original-configuration-" + id)
    }

    private func workspace(
        suite: HanlinAgentTestSuite? = nil,
        variants: [HanlinAgentTestVariant]? = nil,
        runner: HanlinAgentTestRunner = HanlinAgentTestRunner(),
        factory: @escaping HanlinAgentTestRunner.SessionFactory
    ) throws -> HanlinAgentTestingWorkspace {
        HanlinAgentTestingWorkspace(suite: suite ?? self.suite(),
            variants: variants ?? [variant()],
            namespace: try .init(app: "testing-ui-fixture", account: "synthetic",
                workspace: UUID().uuidString, space: "presentation-lifetime"),
            runner: runner, factory: factory)
    }

    private func remainsStable(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .milliseconds(50))
        repeat {
            try await Task.sleep(for: .milliseconds(1))
            #expect(condition())
        } while clock.now < deadline
    }

    @MainActor
    private final class PreparationGate {
        private var entered = false
        private var released = false
        private var suspended: CheckedContinuation<Void, Never>?
        private var observer: CheckedContinuation<Void, Never>?

        func hold() async {
            entered = true
            observer?.resume()
            observer = nil
            if !released { await withCheckedContinuation { suspended = $0 } }
        }

        func waitUntilEntered() async {
            if !entered { await withCheckedContinuation { observer = $0 } }
        }

        func release() {
            released = true
            suspended?.resume()
            suspended = nil
        }
    }
}
