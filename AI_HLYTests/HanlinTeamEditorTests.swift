import Foundation
import Testing
@testable import AI_Hanlin
import HanlinHostContracts
import HanlinPlatformContracts

@MainActor
@Suite("Saved team editor and recorded outcomes")
struct HanlinTeamEditorTests {
    private let owner = UUID()
    private func definition() -> HanlinAgentTeamDefinition {
        .init(title: "Review", goal: "Review the input", members: [
            .init(title: "Reviewer", task: .reference("/goal"), agent: .init(agentID: UUID()))
        ])
    }

    @Test func testEditingPreservesIdentityAndAdvancesOnlyChangedRevision() throws {
        let original = definition()
        #expect(try HanlinTeamEditing.upserting(original, replacing: original, in: [original], ownerID: owner) == [original])
        var draft = original; draft.goal = "Review the changed input"
        let result = try HanlinTeamEditing.upserting(draft, replacing: original, in: [original], ownerID: owner)
        #expect(result[0].id == original.id)
        #expect(result[0].members[0].id == original.members[0].id)
        #expect(result[0].revision == original.revision + 1)
    }

    @Test func testEditorCannotOverwriteConcurrentDefinitionOrSaveCycle() throws {
        let original = definition()
        var changed = original; changed.goal = "Concurrent change"
        #expect(throws: (any Error).self) { try HanlinTeamEditing.upserting(original, replacing: original, in: [changed], ownerID: owner) }
        var cyclic = original
        cyclic.members[0].dependencies = [cyclic.members[0].id]
        #expect(throws: (any Error).self) { try HanlinTeamEditing.upserting(cyclic, replacing: original, in: [original], ownerID: owner) }
    }

    @Test func testDeletingMemberClearsOnlyItsDependencyAndOutputReferences() throws {
        var team = definition(); let first = team.members[0].id
        team.members.append(.init(title: "Summarizer", task: .reference("/goal"), agent: .init(agentID: UUID()), dependencies: [first]))
        team.outputMemberIDs = [first, team.members[1].id]
        let result = HanlinTeamEditing.removingMembers([first], from: team)
        #expect(result.members.map(\.id) == [team.members[1].id])
        #expect(result.members[0].dependencies.isEmpty)
        #expect(result.outputMemberIDs == [team.members[1].id])
        try result.validate(ownerAgentID: owner)
    }

    @Test func testDeletingCandidateRemovesItsRulesAndExplicitFallback() throws {
        let first = UUID(), second = UUID()
        let rule = HanlinAgentRoutingRule(condition: .exists("/inputs/value"), agentID: first)
        let routing = HanlinAgentRoutingConfiguration(mode: .automatic,
            candidates: [.init(agentID: first), .init(agentID: second)], rules: [rule], fallbackAgentID: first)
        let result = HanlinTeamEditing.removingCandidates([first], from: routing)
        #expect(result.candidates.map(\.agentID) == [second])
        #expect(result.rules.isEmpty); #expect(result.fallbackAgentID == nil)
        try result.validate(ownerAgentID: owner)
    }

    @Test func testJSONRoundTripPreservesActualReferencesAndRejectsOwnerDelegation() throws {
        let value = definition()
        let document = try HanlinTeamDocument(value, ownerID: owner)
        #expect(try HanlinTeamEditing.definition(document.data, ownerID: owner) == value)
        var invalid = value; invalid.members[0].agent = .init(agentID: owner)
        #expect(throws: (any Error).self) { try HanlinTeamEditing.definition(JSONEncoder().encode(invalid), ownerID: owner) }
    }

    @Test func testRecordedChildWithoutTerminalEntryIsNotReportedCompletedOrCancelled() {
        let runID = UUID()
        let entry = HanlinTranscriptEntry(runID: runID, step: 0, sequence: 0, payload: .text("Partial output"))
        let member = HanlinTeamRecordedMember(id: runID, memberID: UUID(), conversationID: UUID(), profile: nil, entries: [entry])
        #expect(member.outcome == "recorded")
        #expect(member.output == "Partial output")
        let cancelled = HanlinTeamRecordedMember(id: runID, memberID: member.memberID,
            conversationID: member.conversationID, profile: nil,
            entries: [entry, .init(runID: runID, step: 0, sequence: 1, payload: .cancelled)])
        #expect(cancelled.outcome == "streamCancelled")
        let finished = HanlinTeamRecordedMember(id: runID, memberID: member.memberID,
            conversationID: member.conversationID, profile: nil,
            entries: [entry, .init(runID: runID, step: 0, sequence: 1, payload: .finished(reason: "stop"))])
        #expect(finished.outcome == "streamFinished")
        #expect(finished.outcome != "completed")
    }
}
