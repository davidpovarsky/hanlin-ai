import Foundation
import Testing
@testable import HanlinHostContracts

@Suite("Original intervention history and exact request identity")
struct HanlinAgentInterventionTests {
    private func scope(conversationID: UUID = UUID(), runID: UUID = UUID()) throws -> HanlinAgentInterventionScope {
        let namespace = try HanlinConversationNamespace(app: "fixture", account: "original-account",
            workspace: "workspace", space: "space")
        return .init(session: .init(conversationID: conversationID,
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID())), runID: runID)
    }

    private func record(_ events: [HanlinAgentInterventionEvent], scope: HanlinAgentInterventionScope,
                        version: Int = HanlinConversationRecord.currentFormat) -> HanlinConversationRecord {
        .init(formatVersion: version, namespace: scope.session.context.namespace,
            conversationID: scope.session.conversationID, revision: 7,
            entries: events.enumerated().map { index, event in
                .init(runID: event.request.scope.runID, step: event.appliedStep ?? 0,
                    sequence: UInt64(index + 10), payload: .agentIntervention(event))
            })
    }

    @Test(arguments: [1, 2, 3, 4])
    func originalHistoryReadsWithoutFabricatedInterventions(version: Int) throws {
        let scope = try scope()
        let original = HanlinConversationRecord(formatVersion: version, namespace: scope.session.context.namespace,
            conversationID: scope.session.conversationID, revision: 2,
            entries: [.init(runID: scope.runID, step: 0, sequence: 1, payload: .text("original שלום"))])
        let reopened = try JSONDecoder().decode(HanlinConversationRecord.self, from: JSONEncoder().encode(original))
        try reopened.validate()
        #expect(reopened.entries == original.entries)
        #expect(try reopened.interventionEvents(runID: scope.runID).isEmpty)
        #expect(reopened.formatVersion == version)
    }

    @Test(arguments: [1, 2, 3, 5])
    func newCausalityCannotBeLabeledAsAnOlderOrFutureFormat(version: Int) throws {
        let scope = try scope()
        let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "new input")
        let saved = record([.init(request: request, sequence: 1, status: .queued)], scope: scope, version: version)
        #expect(throws: HanlinHostError.unsupportedVersion) { try saved.validate() }
    }

    @Test func lostAcknowledgmentKeepsOriginalExpectationAcrossOtherControlEvents() throws {
        let scope = try scope()
        let first = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "first")
        let second = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 1, instruction: "second")
        let saved = record([
            .init(request: first, sequence: 1, status: .queued),
            .init(request: second, sequence: 2, status: .queued),
            .init(request: first, sequence: 3, status: .accepted),
            .init(request: first, sequence: 4, status: .applied, appliedStep: 2)
        ], scope: scope)
        let reopened = try JSONDecoder().decode(HanlinConversationRecord.self, from: JSONEncoder().encode(saved))
        try reopened.validate()
        let history = try reopened.interventionEvents(runID: scope.runID)
        #expect(history.map(\.sequence) == [1, 2, 3, 4])
        #expect(history.filter { $0.request.id == first.id }.allSatisfy { $0.request.expectedSequence == 0 })
        #expect(history.last?.appliedStep == 2)
        #expect(history.filter { $0.request.id == second.id }.last?.status == .queued)
    }

    @Test func exactPayloadRejectsUnicodeEquivalentSubstitutionAndChangedExpectation() throws {
        let scope = try scope()
        let first = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "\u{00e9}")
        let decomposed = HanlinAgentInterventionRequest(id: first.id, scope: scope,
            expectedSequence: 0, instruction: "e\u{0301}")
        #expect(first.instruction == decomposed.instruction)
        #expect(try first.canonicalPayloadData() != decomposed.canonicalPayloadData())
        let changedExpectation = HanlinAgentInterventionRequest(id: first.id, scope: scope,
            expectedSequence: 1, instruction: first.instruction)
        for changed in [decomposed, changedExpectation] {
            let saved = record([.init(request: first, sequence: 1, status: .queued),
                .init(request: changed, sequence: 2, status: .accepted)], scope: scope)
            #expect(throws: HanlinHostError.invalidRecord) { try saved.validate() }
        }
        let large = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 9_007_199_254_740_993,
            instruction: "exact integer")
        let decoded = try JSONDecoder().decode(HanlinAgentInterventionRequest.self, from: large.canonicalPayloadData())
        #expect(decoded.expectedSequence == 9_007_199_254_740_993)
    }

    @Test(arguments: ["session", "generation", "run", "conversation", "sequence"])
    func scopeAndControlSequenceCannotBeRebound(change: String) throws {
        let original = try scope()
        let first = HanlinAgentInterventionRequest(scope: original, expectedSequence: 0, instruction: "first")
        let context = original.session.context
        let changedScope = HanlinAgentInterventionScope(session: .init(
            id: change == "session" ? UUID() : original.session.id,
            conversationID: change == "conversation" ? UUID() : original.session.conversationID,
            context: .init(namespace: context.namespace, sceneID: context.sceneID,
                generation: change == "generation" ? UUID() : context.generation)),
            runID: change == "run" ? UUID() : original.runID)
        let changed = HanlinAgentInterventionRequest(id: first.id, scope: changedScope,
            expectedSequence: 0, instruction: first.instruction)
        let saved = record([.init(request: first, sequence: 1, status: .queued),
            .init(request: changed, sequence: change == "sequence" ? 3 : 2, status: .accepted)], scope: original)
        #expect(throws: HanlinHostError.invalidRecord) { try saved.validate() }
    }

    @Test(arguments: [HanlinInterventionReason.runEnded, .runCancelled, .runFailed])
    func pendingCrashHistoryAndGracefulClosureRemainDistinct(reason: HanlinInterventionReason) throws {
        let scope = try scope()
        let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "pending")
        let queued = HanlinAgentInterventionEvent(request: request, sequence: 1, status: .queued)
        let accepted = HanlinAgentInterventionEvent(request: request, sequence: 2, status: .accepted)
        let crash = record([queued, accepted], scope: scope)
        let reopened = try JSONDecoder().decode(HanlinConversationRecord.self, from: JSONEncoder().encode(crash))
        #expect(try reopened.interventionEvents(runID: scope.runID).last?.status == .accepted)
        let closed = record([queued, accepted,
            .init(request: request, sequence: 3, status: .cancelled, reason: reason)], scope: scope)
        try closed.validate()
        #expect(try closed.interventionEvents(runID: scope.runID).last?.reason == reason)
        #expect(try closed.interventionEvents(runID: scope.runID).allSatisfy { $0.appliedStep == nil })
    }

    @Test func illegalStateTransitionsAndAppliedStepMismatchAreRejected() throws {
        let scope = try scope()
        let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "typed")
        let queued = HanlinAgentInterventionEvent(request: request, sequence: 1, status: .queued)
        let accepted = HanlinAgentInterventionEvent(request: request, sequence: 2, status: .accepted)
        let applied = HanlinAgentInterventionEvent(request: request, sequence: 3, status: .applied, appliedStep: 1)
        for events in [[accepted], [queued, .init(request: request, sequence: 2, status: .applied, appliedStep: 1)],
                       [queued, accepted, applied, .init(request: request, sequence: 4, status: .cancelled, reason: .runEnded)],
                       [queued, .init(request: request, sequence: 2, status: .rejected, reason: .runEnded)]] {
            #expect(throws: HanlinHostError.invalidRecord) { try record(events, scope: scope).validate() }
        }
        let valid = record([queued, accepted, applied], scope: scope)
        try valid.validate()
        let wrongStep = HanlinConversationRecord(namespace: valid.namespace, conversationID: valid.conversationID,
            revision: valid.revision, entries: valid.entries.map { entry in
                .init(runID: entry.runID, step: 0, sequence: entry.sequence, payload: entry.payload)
            })
        #expect(throws: HanlinHostError.invalidRecord) { try wrongStep.validate() }
    }

    @Test func terminalRunCannotAdmitNewInputButCanTruthfullyClosePendingHistory() throws {
        let scope = try scope()
        let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "pending")
        let queued = HanlinTranscriptEntry(runID: scope.runID, step: 0, sequence: 1,
            payload: .agentIntervention(.init(request: request, sequence: 1, status: .queued)))
        let finished = HanlinTranscriptEntry(runID: scope.runID, step: 0, sequence: 2, payload: .finished(reason: "stop"))
        func closed(_ event: HanlinAgentInterventionEvent) -> HanlinConversationRecord {
            .init(namespace: scope.session.context.namespace, conversationID: scope.session.conversationID,
                revision: 3, entries: [queued, finished,
                    .init(runID: scope.runID, step: 0, sequence: 3, payload: .agentIntervention(event))])
        }
        #expect(throws: HanlinHostError.invalidRecord) {
            try closed(.init(request: request, sequence: 2, status: .accepted)).validate()
        }
        try closed(.init(request: request, sequence: 2, status: .cancelled, reason: .runEnded)).validate()
        let fresh = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 1, instruction: "too late")
        #expect(throws: HanlinHostError.invalidRecord) {
            try closed(.init(request: fresh, sequence: 2, status: .queued)).validate()
        }
    }
}
