import Foundation
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Skill execution selection lifetime", .serialized, .timeLimit(.minutes(1)))
struct SkillExecutionPlanSelectionTests {
    @Test("Live logs defer split UTF-8 scalars without dropping the completed text")
    func liveOutputKeepsCompleteScalars() {
        var prefix = ""
        for scalar in "Aש€🌍👩🏽‍💻".unicodeScalars {
            let bytes = Array(String(scalar).utf8)
            for count in 0..<bytes.count {
                let snapshot = Data(prefix.utf8) + Data(bytes.prefix(count))
                #expect(SkillExecutionPlanSelection.livePreview(snapshot) == prefix)
            }
            prefix.unicodeScalars.append(scalar)
            #expect(SkillExecutionPlanSelection.livePreview(Data(prefix.utf8)) == prefix)
        }
        for malformed in [Data([0xFF, 65]), Data([0xED, 0xA0]), Data([0xF4, 0x90, 0x80])] {
            #expect(SkillExecutionPlanSelection.livePreview(malformed) == String(decoding: malformed, as: UTF8.self))
        }
    }

    @Test("A plan and policy are published together after both asynchronous lookups finish")
    func publishesOnlyAfterPolicyCompletes() async throws {
        let policy = SuspendedValue<String>()
        var published: Facts?
        let request = Task { @MainActor in
            try await SkillExecutionPlanSelection.refresh {
                "current-plan"
            } loadPolicy: {
                await policy.value()
            } isCurrent: {
                true
            } publish: { plan, policy in
                published = Facts(plan: plan, policy: policy, receipt: "current-receipt", output: "current-output")
            }
        }
        await policy.waitUntilSuspended()
        #expect(published == nil)
        policy.resume(returning: "current-policy")
        try await request.value
        #expect(published == Facts(plan: "current-plan", policy: "current-policy",
                                   receipt: "current-receipt", output: "current-output"))
    }

    @Test("A late plan cannot request policy or replace a newer operation for the same selection")
    func latePlanCannotReplaceNewerOperation() async throws {
        let oldPlan = SuspendedValue<String>()
        var revision = UUID()
        let oldRevision = revision
        var published: Facts?
        var oldPolicyRequested = false
        var publications = 0
        let oldRequest = Task { @MainActor in
            try await SkillExecutionPlanSelection.refresh {
                await oldPlan.value()
            } loadPolicy: {
                oldPolicyRequested = true
                return "old-policy"
            } isCurrent: {
                revision == oldRevision
            } publish: { plan, policy in
                publications += 1
                published = Facts(plan: plan, policy: policy, receipt: "old-receipt", output: "old-output")
            }
        }
        await oldPlan.waitUntilSuspended()
        revision = UUID()
        try await SkillExecutionPlanSelection.refresh {
            "current-plan"
        } loadPolicy: {
            "current-policy"
        } isCurrent: {
            true
        } publish: { plan, policy in
            publications += 1
            published = Facts(plan: plan, policy: policy, receipt: "current-receipt", output: "current-output")
        }
        let current = published
        oldPlan.resume(returning: "old-plan")
        try await oldRequest.value
        #expect(published == current)
        #expect(publications == 1)
        #expect(!oldPolicyRequested)
    }

    @Test("A policy that ignores cancellation cannot overwrite a changed selection before its task restarts")
    func latePolicyCannotReplaceNewSelection() async throws {
        let oldPolicy = SuspendedValue<String>()
        var selection = "skill-a:scripts/run.py:localPython:1"
        let oldSelection = selection
        var published: Facts?
        var publications = 0
        let oldRequest = Task { @MainActor in
            try await SkillExecutionPlanSelection.refresh {
                "old-plan"
            } loadPolicy: {
                await oldPolicy.value()
            } isCurrent: {
                selection == oldSelection
            } publish: { plan, policy in
                publications += 1
                published = Facts(plan: plan, policy: policy, receipt: "old-receipt", output: "old-output")
            }
        }
        await oldPolicy.waitUntilSuspended()
        // The picker can change before SwiftUI starts the replacement .task.
        // Deliberately leave the old request uncancelled: identity alone must protect the UI.
        selection = "skill-a:scripts/run.py:node:1"
        try await SkillExecutionPlanSelection.refresh {
            "current-plan"
        } loadPolicy: {
            "current-policy"
        } isCurrent: {
            true
        } publish: { plan, policy in
            publications += 1
            published = Facts(plan: plan, policy: policy, receipt: "current-receipt", output: "current-output")
        }
        let current = published
        oldPolicy.resume(returning: "old-policy")
        try await oldRequest.value
        #expect(published == current)
        #expect(publications == 1)
    }

    @Test("Cancellation during a noncooperative plan lookup prevents more reads and publication")
    func cancelledPlanCannotRequestPolicyOrPublish() async throws {
        let plan = SuspendedValue<String>()
        var policyRequested = false
        var published = false
        let request = Task { @MainActor in
            try await SkillExecutionPlanSelection.refresh {
                await plan.value()
            } loadPolicy: {
                policyRequested = true
                return "policy"
            } isCurrent: {
                true
            } publish: { _, _ in
                published = true
            }
        }
        await plan.waitUntilSuspended()
        request.cancel()
        plan.resume(returning: "plan")
        try await request.value
        #expect(!policyRequested)
        #expect(!published)
    }

    @Test("Cancellation while policy is suspended prevents its late result from being published")
    func cancelledPolicyCannotPublish() async throws {
        let policy = SuspendedValue<String>()
        var published = false
        let request = Task { @MainActor in
            try await SkillExecutionPlanSelection.refresh {
                "plan"
            } loadPolicy: {
                await policy.value()
            } isCurrent: {
                true
            } publish: { _, _ in
                published = true
            }
        }
        await policy.waitUntilSuspended()
        request.cancel()
        policy.resume(returning: "policy")
        try await request.value
        #expect(!published)
    }

    @Test("A failed obsolete lookup cannot replace a newer request's presentation error")
    func staleFailureCannotReplaceCurrentPresentation() async {
        let failure = SuspendedValue<Void>()
        var isCurrent = true
        var displayedError = "current-error"
        let oldRequest = Task { @MainActor in
            do {
                try await SkillExecutionPlanSelection.refresh { () async throws -> String in
                    await failure.value()
                    throw TestFailure.plan
                } loadPolicy: {
                    "unused-policy"
                } isCurrent: {
                    isCurrent
                } publish: { _, _ in
                    Issue.record("An unsuccessful request must not publish")
                }
            } catch {
                displayedError = "obsolete-error"
            }
        }
        await failure.waitUntilSuspended()
        isCurrent = false
        failure.resume(returning: ())
        await oldRequest.value
        #expect(displayedError == "current-error")
    }

    @Test("A current lookup failure is still reported to the view")
    func currentFailureRemainsVisible() async {
        let failure = SuspendedValue<Void>()
        var reported = false
        let request = Task { @MainActor in
            do {
                try await SkillExecutionPlanSelection.refresh { () async throws -> String in
                    await failure.value()
                    throw TestFailure.plan
                } loadPolicy: {
                    "unused-policy"
                } isCurrent: {
                    true
                } publish: { _, _ in
                    Issue.record("An unsuccessful request must not publish")
                }
            } catch {
                reported = (error as? TestFailure) == .plan
            }
        }
        await failure.waitUntilSuspended()
        failure.resume(returning: ())
        await request.value
        #expect(reported)
    }

    @Test("A cancelled operation refreshes current facts without clearing its receipt or partial output")
    func cancelledOperationRefreshKeepsItsReceiptAndOutput() async throws {
        let start = SuspendedValue<Void>()
        let plan = SuspendedValue<String>()
        var published = Facts(plan: "pre-start-unknown", policy: "current-policy",
                              receipt: "CANCELLED", output: "STARTED_partial-output")
        let request = Task { @MainActor in
            await start.value()
            #expect(Task.isCancelled)
            try await SkillExecutionPlanSelection.refreshCancelledPlan {
                #expect(!Task.isCancelled, "Passive receipt refresh must run outside the cancelled observer")
                return await plan.value()
            } isCurrent: {
                true
            } publish: {
                published.plan = $0
            }
        }
        await start.waitUntilSuspended()
        request.cancel()
        start.resume(returning: ())
        await plan.waitUntilSuspended()
        #expect(published.receipt == "CANCELLED")
        #expect(published.output == "STARTED_partial-output")
        plan.resume(returning: "observed-running-engine")
        try await request.value
        #expect(published == Facts(plan: "observed-running-engine", policy: "current-policy",
                                   receipt: "CANCELLED", output: "STARTED_partial-output"))
    }

    @Test("A cancellation refresh cannot publish after another selection becomes current")
    func lateCancelledRefreshCannotReplaceNewSelection() async throws {
        let oldPlan = SuspendedValue<String>()
        var isCurrent = true
        var published = Facts(plan: "old-plan", policy: "old-policy", receipt: "CANCELLED", output: "old-partial")
        let oldRequest = Task { @MainActor in
            try await SkillExecutionPlanSelection.refreshCancelledPlan {
                await oldPlan.value()
            } isCurrent: {
                isCurrent
            } publish: {
                published.plan = $0
            }
        }
        await oldPlan.waitUntilSuspended()
        oldRequest.cancel()
        isCurrent = false
        published = Facts(plan: "current-plan", policy: "current-policy",
                          receipt: "current-receipt", output: "current-output")
        let current = published
        oldPlan.resume(returning: "old-refreshed-plan")
        try await oldRequest.value
        #expect(published == current)
    }

    private struct Facts: Equatable {
        var plan: String
        let policy: String
        let receipt: String
        let output: String
    }

    private enum TestFailure: Error, Equatable { case plan }

    /// A deliberate noncooperative dependency: cancellation does not resume it.
    /// Tests control the exact await boundary instead of depending on timing or sleeps.
    @MainActor
    private final class SuspendedValue<Value: Sendable> {
        private var continuation: CheckedContinuation<Value, Never>?
        private var suspendedWaiter: CheckedContinuation<Void, Never>?
        private var didSuspend = false

        func value() async -> Value {
            await withCheckedContinuation { continuation in
                precondition(self.continuation == nil)
                self.continuation = continuation
                didSuspend = true
                suspendedWaiter?.resume(returning: ())
                suspendedWaiter = nil
            }
        }

        func waitUntilSuspended() async {
            if didSuspend { return }
            await withCheckedContinuation { suspendedWaiter = $0 }
        }

        func resume(returning value: Value) {
            guard let continuation else { preconditionFailure("The lookup must be suspended before resuming") }
            self.continuation = nil
            continuation.resume(returning: value)
        }
    }
}
