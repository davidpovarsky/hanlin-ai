import Foundation
import HanlinHostContracts
import Testing

@Suite struct HanlinNewAgentDraftRecordTests {
    private func value() -> HanlinNewAgentDraftRecord.Value {
        .init(profile: .init(name: "", model: .init(provider: "", modelID: "")),
              selectedModelID: nil, hidden: true, goal: "Research")
    }

    @Test func incompleteFormAndUnappliedProviderReviewReopenOnTheirOriginalConversation() throws {
        let id = UUID()
        var draft = value()
        var record = try HanlinNewAgentDraftRecord(conversationID: id, draft: draft)
        var proposed = draft.profile
        proposed.name = "Research"
        let source = HanlinAgentAuthoringSource(conversationID: id, responseRowID: UUID(), uiRunID: UUID(),
            canonicalRunID: nil, model: .init(provider: "provider", modelID: "creator"))
        draft.review = .init(proposal: .init(profile: proposed), report: .init(findings: []), source: source)
        #expect(try record.stage(draft, expectedRevision: 1))
        let reopened = try JSONDecoder().decode(HanlinNewAgentDraftRecord.self, from: JSONEncoder().encode(record))
        try reopened.validate(for: id)
        #expect(reopened.state == .editing(draft) && draft.profile.name.isEmpty && draft.source == nil)
        #expect(throws: HanlinAgentProfileError.identityMismatch) { try reopened.validate(for: UUID()) }
        draft.review = .init(proposal: .init(profile: proposed), report: .init(findings: []),
            source: .init(conversationID: UUID(), responseRowID: UUID(), uiRunID: UUID(), canonicalRunID: nil, model: source.model))
        #expect(throws: HanlinAgentProfileError.identityMismatch) { try record.stage(draft, expectedRevision: 2) }
        #expect(record == reopened)
    }

    @Test func staleWindowAndLateGenerationCannotReplaceDiscardedOrCommittedDraft() throws {
        var draft = value()
        var record = try HanlinNewAgentDraftRecord(conversationID: UUID(), draft: draft)
        #expect(try !record.stage(draft, expectedRevision: 1))
        draft.goal = "Revised"
        #expect(try record.stage(draft, expectedRevision: 1))
        #expect(throws: HanlinAgentProfileError.revisionConflict) { try record.discard(expectedRevision: 1) }
        var saved = record
        #expect(try saved.finish(profileID: draft.profile.id, expectedRevision: 2))
        #expect(try !saved.finish(profileID: draft.profile.id, expectedRevision: 2))
        #expect(throws: HanlinAgentProfileError.revisionConflict) { try saved.stage(draft, expectedRevision: 2) }
        #expect(try record.discard(expectedRevision: 2))
        #expect(try !record.discard(expectedRevision: 2))
        #expect(throws: HanlinAgentProfileError.revisionConflict) { try record.finish(profileID: draft.profile.id, expectedRevision: 2) }
        #expect(record.state == .discarded && saved.state == .committed(draft.profile.id))
    }
}
