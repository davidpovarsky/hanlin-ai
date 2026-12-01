import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Skill Center canonical compatibility presentation", .serialized, .timeLimit(.minutes(1)))
struct SkillCenterCompatibilityPresentationTests {
    typealias C = SkillRuntimeContract
    typealias Presentation = SkillCenterCompatibilityPresentation
    typealias Action = Presentation.Action

    @Test("Passive instruction parsing stays PARSE_ONLY and never requests a recheck")
    func instructionParsingIsNotVerifiedExecution() async {
        let presentation = Presentation()
        let action = Action(path: nil, engine: nil)
        let plan = makePlan(action, readiness: .verified)
        #expect(plan.readiness == .verified)
        #expect(plan.lastTest == nil)
        var rechecks = 0
        await presentation.refresh(isEnabled: true, discover: { [action] },
            performRecheck: { _ in rechecks += 1 }, loadPlan: { _ in plan },
            loadPolicy: { nil }, isCurrent: { true })
        #expect(presentation.statusSummary == "PARSE_ONLY")
        #expect(rechecks == 0)
        #expect(!presentation.isLoading)
    }

    @Test("Each displayed state and missing-package handle comes from the original planner")
    func canonicalReadinessAndRemediationArePreserved() async {
        let readiness: [C.Readiness] = [.verified, .likely, .partial, .needsInstall, .unsupported, .unknown]
        let actions = readiness.map { Action(path: "scripts/\($0.rawValue).mjs", engine: .node) }
        let plans = Dictionary(uniqueKeysWithValues: zip(actions, readiness).map {
            ($0.0.id, makePlan($0.0, readiness: $0.1))
        })
        let presentation = Presentation()
        await refresh(presentation, actions: actions) { action in plans[action.id]! }
        #expect(presentation.entries.map(\.status) == readiness.map(\.rawValue))
        #expect(presentation.statusSummary.contains("VERIFIED × 1"))
        #expect(presentation.statusSummary.contains("UNKNOWN × 1"))
        #expect(presentation.statusSummary != "VERIFIED")
        let missing = presentation.entries.first { $0.plan?.readiness == .needsInstall }
        #expect(missing?.remediation.first?.manager == .nodePackages)
        #expect(missing?.remediation.first?.target == "fixture-dependency")
        #expect(presentation.entries.first { $0.plan?.readiness == .partial }?.remediation.isEmpty == true)
        #expect(presentation.entries.first { $0.plan?.readiness == .unsupported }?.remediation.isEmpty == true)
        #expect(presentation.entries.first { $0.plan?.readiness == .verified }?.plan?.lastTest?.outcome == .passed)
    }

    @Test("Install suggestions do not turn unknown compatibility into missing dependencies or success")
    func suggestionsRemainSeparateFromReadiness() async throws {
        let presentation = Presentation()
        let action = Action(path: "scripts/run.mjs", engine: .node)
        let policy = try policyWithInstallHints()
        await presentation.refresh(isEnabled: true, discover: { [action] },
            performRecheck: { _ in Issue.record("Passive inspection must not recheck") },
            loadPlan: { action in makePlan(action, readiness: .unknown) },
            loadPolicy: { policy }, isCurrent: { true })
        #expect(presentation.statusSummary == "UNKNOWN")
        #expect(presentation.entries[0].remediation.isEmpty)
        #expect(presentation.installHints.map(\.target) == ["@hanlin-fixture/policy@1.0.0", "fixture-formula"])
        #expect(Presentation.manager(for: presentation.installHints[0]) == .nodePackages)
        #expect(Presentation.manager(for: presentation.installHints[1]) == nil)
    }

    @Test("Only an explicit current action is rechecked, then every passive plan is refreshed")
    func explicitRecheckUsesSelectedActionAndRefreshesFacts() async {
        let first = Action(path: "scripts/a.mjs", engine: .node)
        let selected = Action(path: "scripts/b.py", engine: .python)
        let presentation = Presentation()
        var calls: [String] = []
        await presentation.refresh(isEnabled: true, discover: { [first, selected] }, recheck: selected,
            performRecheck: { action in calls.append("recheck:" + action.id) },
            loadPlan: { action in
                calls.append("plan:" + action.id)
                return makePlan(action, readiness: .likely)
            }, loadPolicy: { calls.append("policy"); return nil }, isCurrent: { true })
        #expect(calls == ["recheck:" + selected.id, "plan:" + first.id, "plan:" + selected.id, "policy"])
        #expect(presentation.entries.map(\.status) == ["LIKELY", "LIKELY"])
        #expect(presentation.entries.allSatisfy { $0.plan?.lastTest == nil })
        #expect(!presentation.isRechecking)
    }

    @Test("Runtime changes during later plan or policy reads schedule one passive refresh without restarting")
    func runtimeChangesDuringRecheckCoalesceIntoPassiveRefresh() async {
        for suspendPolicy in [false, true] {
            let first = Action(path: "scripts/first.mjs", engine: .node)
            let selected = Action(path: "scripts/selected.py", engine: .python)
            let actions = [first, selected]
            let suspended = SuspendedValue<Void>()
            let presentation = Presentation()
            var runtimeChanged = false
            var rechecks = 0
            var planReads = 0
            var passiveRequests = 0
            var passiveTask: Task<Void, Never>?
            let request = Task { @MainActor in
                await presentation.refresh(isEnabled: true, discover: { actions }, recheck: selected,
                    performRecheck: { _ in rechecks += 1 },
                    loadPlan: { action in
                        planReads += 1
                        // Sample before the notification, as an earlier engine plan does.
                        let sampled = makePlan(action, readiness: runtimeChanged ? .unknown : .likely)
                        if !suspendPolicy && action == selected { await suspended.value() }
                        return sampled
                    },
                    loadPolicy: {
                        if suspendPolicy { await suspended.value() }
                        return nil
                    }, isCurrent: { true },
                    requestPassiveRefresh: {
                        passiveRequests += 1
                        passiveTask = Task { @MainActor in
                            await refresh(presentation, actions: actions) { action in
                                planReads += 1
                                return makePlan(action, readiness: runtimeChanged ? .unknown : .likely)
                            }
                        }
                    })
            }
            await suspended.waitUntilSuspended()
            #expect(presentation.isRechecking)
            #expect(rechecks == 1)
            #expect(planReads == 2)
            runtimeChanged = true
            #expect(!presentation.runtimeAvailabilityDidChange())
            #expect(!presentation.runtimeAvailabilityDidChange())
            #expect(passiveRequests == 0)
            #expect(!request.isCancelled)
            suspended.resume(returning: ())
            await request.value
            await passiveTask?.value
            #expect(passiveRequests == 1)
            #expect(rechecks == 1)
            #expect(planReads == 4)
            #expect(presentation.entries.map(\.status) == ["UNKNOWN", "UNKNOWN"])
            #expect(!presentation.isLoading)
            #expect(!presentation.isRechecking)
            #expect(presentation.runtimeAvailabilityDidChange())
        }
    }

    @Test("A replaced recheck cannot use a queued notification to refresh its successor")
    func retiredRecheckDoesNotRefreshNewSelection() async {
        let old = Action(path: "scripts/old.mjs", engine: .node)
        let current = Action(path: "scripts/current.py", engine: .python)
        let suspended = SuspendedValue<SkillRuntimeOpenClaw.Report?>()
        let presentation = Presentation()
        var passiveRequests = 0
        let request = Task { @MainActor in
            await presentation.refresh(isEnabled: true, discover: { [old] }, recheck: old,
                performRecheck: { _ in },
                loadPlan: { action in makePlan(action, readiness: .likely) },
                loadPolicy: { await suspended.value() }, isCurrent: { true },
                requestPassiveRefresh: { passiveRequests += 1 })
        }
        await suspended.waitUntilSuspended()
        #expect(!presentation.runtimeAvailabilityDidChange())
        await refresh(presentation, actions: [current]) { action in makePlan(action, readiness: .unknown) }
        suspended.resume(returning: nil)
        await request.value
        #expect(passiveRequests == 0)
        #expect(presentation.entries.map(\.action) == [current])
        #expect(presentation.statusSummary == "UNKNOWN")
        #expect(!presentation.isRechecking)
    }

    @Test("A disabled or invalidated row discards runtime notifications queued during recheck")
    func retiredRowDoesNotRestartAfterRuntimeChange() async {
        for invalidate in [false, true] {
            let action = Action(path: "scripts/run.mjs", engine: .node)
            let suspended = SuspendedValue<SkillRuntimeOpenClaw.Report?>()
            let presentation = Presentation()
            var current = true
            var passiveRequests = 0
            let request = Task { @MainActor in
                await presentation.refresh(isEnabled: true, discover: { [action] }, recheck: action,
                    performRecheck: { _ in },
                    loadPlan: { action in makePlan(action, readiness: .likely) },
                    loadPolicy: { await suspended.value() }, isCurrent: { current },
                    requestPassiveRefresh: { passiveRequests += 1 })
            }
            await suspended.waitUntilSuspended()
            #expect(!presentation.runtimeAvailabilityDidChange())
            current = false
            if invalidate { presentation.invalidate() }
            suspended.resume(returning: nil)
            await request.value
            #expect(passiveRequests == 0)
            #expect(presentation.entries.allSatisfy { $0.plan == nil })
            #expect(!presentation.isLoading)
            #expect(!presentation.isRechecking)
        }
    }

    @Test("Disabled rows and actions removed after opening the menu cannot request runtime work")
    func disabledOrRemovedActionsCannotRecheck() async {
        let action = Action(path: "scripts/removed.mjs", engine: .node)
        let presentation = Presentation()
        var discoveries = 0
        var runtimeCalls = 0
        await presentation.refresh(isEnabled: false, discover: { discoveries += 1; return [action] }, recheck: action,
            performRecheck: { _ in runtimeCalls += 1 },
            loadPlan: { action in runtimeCalls += 1; return makePlan(action, readiness: .verified) },
            loadPolicy: { nil }, isCurrent: { true })
        #expect(discoveries == 0)
        #expect(runtimeCalls == 0)
        #expect(presentation.entries.isEmpty)
        await presentation.refresh(isEnabled: true, discover: { [] }, recheck: action,
            performRecheck: { _ in runtimeCalls += 1 },
            loadPlan: { action in runtimeCalls += 1; return makePlan(action, readiness: .verified) },
            loadPolicy: { nil }, isCurrent: { true })
        #expect(runtimeCalls == 0)
        #expect(presentation.entries.isEmpty)
        #expect(!presentation.isLoading)
    }

    @Test("A late noncooperative plan cannot repopulate a disabled or disappeared row")
    func invalidationRejectsLatePlan() async {
        let action = Action(path: "scripts/old.mjs", engine: .node)
        let suspended = SuspendedValue<C.ExecutionPlan>()
        let presentation = Presentation()
        let request = Task { @MainActor in
            await refresh(presentation, actions: [action]) { _ in await suspended.value() }
        }
        await suspended.waitUntilSuspended()
        presentation.invalidate()
        suspended.resume(returning: makePlan(action, readiness: .verified))
        await request.value
        #expect(presentation.entries.isEmpty)
        #expect(presentation.statusSummary == "UNKNOWN")
        #expect(!presentation.isLoading)
    }

    @Test("Replacing the source or engine preserves the new result when the old plan finishes last")
    func newerSourceAndEngineOwnThePresentation() async {
        let old = Action(path: "scripts/old.mjs", engine: .node)
        let current = Action(path: "scripts/current.py", engine: .python)
        let suspended = SuspendedValue<C.ExecutionPlan>()
        let presentation = Presentation()
        let oldRequest = Task { @MainActor in
            await refresh(presentation, actions: [old]) { _ in await suspended.value() }
        }
        await suspended.waitUntilSuspended()
        await refresh(presentation, actions: [current]) { action in makePlan(action, readiness: .likely) }
        suspended.resume(returning: makePlan(old, readiness: .verified))
        await oldRequest.value
        #expect(presentation.entries.map(\.action) == [current])
        #expect(presentation.statusSummary == "LIKELY")
        #expect(presentation.entries[0].plan?.selectedEngine == .python)
    }

    @Test("An obsolete policy cannot restore old installation suggestions")
    func latePolicyCannotReplaceCurrentSuggestions() async throws {
        let old = Action(path: "scripts/old.mjs", engine: .node)
        let current = Action(path: "scripts/current.py", engine: .python)
        let suspended = SuspendedValue<SkillRuntimeOpenClaw.Report?>()
        let presentation = Presentation()
        let oldRequest = Task { @MainActor in
            await presentation.refresh(isEnabled: true, discover: { [old] },
                performRecheck: { _ in Issue.record("Unexpected recheck") },
                loadPlan: { action in makePlan(action, readiness: .likely) },
                loadPolicy: { await suspended.value() }, isCurrent: { true })
        }
        await suspended.waitUntilSuspended()
        await refresh(presentation, actions: [current]) { action in makePlan(action, readiness: .unknown) }
        suspended.resume(returning: try policyWithInstallHints())
        await oldRequest.value
        #expect(presentation.entries.map(\.action) == [current])
        #expect(presentation.installHints.isEmpty)
        #expect(presentation.statusSummary == "UNKNOWN")
    }

    @Test("Cancelled rechecks do not continue into passive reads or publish success")
    func cancelledRecheckDoesNotLoadOrPublish() async {
        let action = Action(path: "scripts/run.mjs", engine: .node)
        let suspended = SuspendedValue<Void>()
        let presentation = Presentation()
        var planReads = 0
        var passiveRequests = 0
        let request = Task { @MainActor in
            await presentation.refresh(isEnabled: true, discover: { [action] }, recheck: action,
                performRecheck: { _ in await suspended.value() },
                loadPlan: { action in planReads += 1; return makePlan(action, readiness: .verified) },
                loadPolicy: { nil }, isCurrent: { true },
                requestPassiveRefresh: { passiveRequests += 1 })
        }
        await suspended.waitUntilSuspended()
        #expect(presentation.isRechecking)
        #expect(!presentation.runtimeAvailabilityDidChange())
        request.cancel()
        suspended.resume(returning: ())
        await request.value
        #expect(planReads == 0)
        #expect(passiveRequests == 0)
        #expect(presentation.entries.allSatisfy { $0.plan == nil })
        #expect(presentation.statusSummary == "UNKNOWN")
        #expect(!presentation.isRechecking)
    }

    @Test("A failed action stays unknown while independent original action facts remain visible")
    func failedActionDoesNotEraseOtherFacts() async {
        let failed = Action(path: "scripts/unreadable.mjs", engine: .node)
        let current = Action(path: "scripts/current.py", engine: .python)
        let presentation = Presentation()
        await refresh(presentation, actions: [failed, current]) { action in
            if action == failed { throw FixtureFailure.unreadable }
            return makePlan(action, readiness: .likely)
        }
        #expect(presentation.entries.map(\.status) == ["UNKNOWN", "LIKELY"])
        #expect(presentation.entries[0].errorMessage != nil)
        #expect(presentation.entries[1].errorMessage == nil)
        #expect(!presentation.isLoading)
    }

    private func refresh(_ presentation: Presentation, actions: [Action],
                         plan: @MainActor (Action) async throws -> C.ExecutionPlan) async {
        await presentation.refresh(isEnabled: true, discover: { actions },
            performRecheck: { _ in Issue.record("Passive refresh requested a recheck") },
            loadPlan: plan, loadPolicy: { nil }, isCurrent: { true })
    }

    /// Real pure-planner output from synthetic bound observations. This is unit
    /// evidence for UI projection, not a claim about an installed native engine.
    private func makePlan(_ action: Action, readiness: C.Readiness) -> C.ExecutionPlan {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let source = String(repeating: "a", count: 64)
        let actionHash = String(repeating: "b", count: 64)
        let invocation = String(repeating: "c", count: 64)
        let engine = action.engine ?? .node
        let binding = C.EngineBinding(engineID: engine, engineVersion: "fixture",
            engineFingerprint: String(repeating: "d", count: 64), environmentID: "skill/fixture",
            environmentFingerprint: String(repeating: "e", count: 64))
        let declared = C.SourceEvidence(kind: .declared, producer: "unit-fixture", producerVersion: "1",
            sourceID: "fixture", sourceVersion: nil, sourceFingerprint: source, observedAt: nil, artifactReference: nil)
        let observed = C.SourceEvidence(kind: .observed, producer: "unit-observation", producerVersion: "1",
            sourceID: engine.rawValue, sourceVersion: "fixture", sourceFingerprint: binding.engineFingerprint,
            observedAt: now, artifactReference: nil)
        var requirements: [C.SkillRequirement] = []
        var facts: [C.CapabilityFact] = []
        if action.path != nil {
            let key = C.RequirementKey(kind: .engine, name: engine.rawValue, versionConstraint: nil)
            requirements.append(.init(id: "engine", key: key, evidence: declared))
            facts.append(.init(requirement: key, binding: binding, status: .available,
                resolvedVersion: "fixture", resolvedPath: nil, evidence: observed))
            if [.partial, .needsInstall, .unsupported].contains(readiness) {
                let module = C.RequirementKey(kind: .module, name: "fixture-dependency", versionConstraint: nil)
                requirements.append(.init(id: "dependency", key: module, evidence: declared))
                let status: C.FactStatus = readiness == .needsInstall ? .missing : readiness == .unsupported ? .unsupported : .unknown
                facts.append(.init(requirement: module, binding: binding, status: status,
                    resolvedVersion: nil, resolvedPath: nil, evidence: observed))
            }
        }
        let runtimeAction = C.Action(id: action.path ?? "instructions",
            kind: action.path == nil ? .instructions : .script, skillID: "fixture",
            sourceFingerprint: source, actionFingerprint: actionHash, invocationFingerprint: invocation,
            relativePath: action.path, environmentID: binding.environmentID, engineID: action.engine,
            requirements: requirements, requirementsComplete: readiness != .unknown)
        let test: C.ExecutionTest?
        if action.path != nil, readiness == .verified {
            test = .init(actionID: runtimeAction.id, sourceFingerprint: source, actionFingerprint: actionHash,
                invocationFingerprint: invocation, binding: binding, outcome: .passed,
                evidence: .init(kind: .tested, producer: "unit-execution", producerVersion: "1",
                    sourceID: "fixture", sourceVersion: nil, sourceFingerprint: actionHash,
                    observedAt: now, artifactReference: "unit-receipt"))
        } else { test = nil }
        return SkillRuntimePlanner.evaluate(action: runtimeAction,
            engineFacts: action.path == nil ? nil : .init(engineID: engine, binding: binding, facts: facts),
            lastTest: test, freshness: .init(notBefore: now.addingTimeInterval(-1), now: now))
    }

    private func policyWithInstallHints() throws -> SkillRuntimeOpenClaw.Report {
        let json = """
        {"metadataStatus":"supported","declaredMetadata":true,
         "rawUpstreamResult":{"selected":true,"included":true,"optimisticIncluded":true,"eligible":true},
         "known":true,"invocation":{"userInvocable":false,"disableModelInvocation":true},
         "installHints":[{"kind":"node","package":"@hanlin-fixture/policy@1.0.0"},
                         {"kind":"brew","formula":"fixture-formula"}],
         "unobserved":[],"factScope":"native","executionVerified":false}
        """
        return try JSONDecoder().decode(SkillRuntimeOpenClaw.Report.self, from: Data(json.utf8))
    }

    private enum FixtureFailure: Error { case unreadable }

    @MainActor
    private final class SuspendedValue<Value: Sendable> {
        private var continuation: CheckedContinuation<Value, Never>?
        private var waiter: CheckedContinuation<Void, Never>?
        private var didSuspend = false

        func value() async -> Value {
            await withCheckedContinuation { continuation in
                precondition(self.continuation == nil)
                self.continuation = continuation
                didSuspend = true
                waiter?.resume(returning: ())
                waiter = nil
            }
        }

        func waitUntilSuspended() async {
            if didSuspend { return }
            await withCheckedContinuation { waiter = $0 }
        }

        func resume(returning value: Value) {
            guard let continuation else { preconditionFailure("Lookup has not suspended") }
            self.continuation = nil
            continuation.resume(returning: value)
        }
    }
}
