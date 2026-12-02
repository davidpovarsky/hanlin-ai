import Foundation
import HanlinHostContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor struct HanlinNewAgentDraftPersistenceTests {
    private func container() throws -> ModelContainer {
        let schema = Schema([ChatRecords.self, ChatMessages.self, AllModels.self])
        return try ModelContainer(for: schema, configurations: [
            ModelConfiguration(
                "HanlinNewAgentDraftPersistence-\(UUID().uuidString)",
                isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
        ])
    }

    private func draft() -> HanlinNewAgentDrafts.Value {
        .init(profile: .init(name: "Draft", model: .init(provider: "fixture", modelID: "base")),
            selectedModelID: nil, hidden: true, goal: "Review sources")
    }

    @Test func changesReopenOnOneOriginalRowAndStaleDiscardPreservesThem() throws {
        let owner = try container()
        var original = draft()
        let first = try HanlinNewAgentDrafts.save(original, replacing: nil, in: owner)
        #expect(try HanlinNewAgentDrafts.save(original, replacing: first, in: owner) == first)
        original.goal = "Edited goal"
        let second = try HanlinNewAgentDrafts.save(original, replacing: first, in: owner)
        #expect(throws: HanlinAgentProfileError.revisionConflict) { try HanlinNewAgentDrafts.discard(first, in: owner) }
        #expect(try HanlinNewAgentDrafts.load(second.id, in: owner)?.1 == original)
        #expect(try ModelContext(owner).fetch(FetchDescriptor<ChatRecords>()).count == 1)
        #expect(try ModelContext(owner).fetch(FetchDescriptor<AllModels>()).isEmpty)
        let other = try container()
        #expect(throws: HanlinHostError.staleContext) { try HanlinNewAgentDrafts.discard(second, in: other) }
        try HanlinNewAgentDrafts.discard(second, in: owner)
        try HanlinNewAgentDrafts.discard(second, in: owner)
        #expect(try HanlinNewAgentDrafts.load(second.id, in: owner) == nil)
        #expect(throws: HanlinAgentProfileError.revisionConflict) { try HanlinNewAgentDrafts.save(original, replacing: second, in: owner) }
    }

    @Test func failedCommitRetainsReviewAndSuccessfulRetryCreatesExactlyOneAgent() throws {
        let owner = try container()
        var value = draft()
        let initial = try HanlinNewAgentDrafts.save(value, replacing: nil, in: owner)
        value.review = .init(proposal: .init(profile: value.profile), report: .init(findings: []),
            source: .init(conversationID: initial.id, responseRowID: UUID(), uiRunID: UUID(),
                canonicalRunID: nil, model: value.profile.model))
        let handle = try HanlinNewAgentDrafts.save(value, replacing: initial, in: owner)
        #expect(throws: HanlinHostError.invalidRecord) {
            try HanlinNewAgentDrafts.commit(handle, profile: value.profile, in: owner) { _ in throw HanlinHostError.invalidRecord }
        }
        #expect(try HanlinNewAgentDrafts.load(handle.id, in: owner)?.1.review == value.review)
        let create: (ModelContext) throws -> AllModels = { context in
            let row = AllModels(id: value.profile.id, name: "base", displayName: "Draft", identity: "agent", position: 1, company: "fixture")
            try row.setAgentProfile(value.profile, in: context)
            return row
        }
        try HanlinNewAgentDrafts.commit(handle, profile: value.profile, in: owner, create: create)
        try HanlinNewAgentDrafts.commit(handle, profile: value.profile, in: owner) { _ in throw HanlinHostError.invalidRecord }
        #expect(try HanlinNewAgentDrafts.load(handle.id, in: owner) == nil)
        #expect(try ModelContext(owner).fetch(FetchDescriptor<AllModels>()).map(\.id) == [value.profile.id])
        #expect(try ModelContext(owner).fetch(FetchDescriptor<ChatRecords>()).map(\.id) == [handle.id])
    }
}
