import Foundation
import HanlinHostContracts
import Testing

@Suite struct ConversationForkTests {
    private var scope: HanlinConversationNamespace { try! namespace(sourceID) }

    private func namespace(_ id: UUID, account: String = "a") throws -> HanlinConversationNamespace {
        try HanlinConversationNamespace(app: "navon", account: account, workspace: "w", space: id.uuidString)
    }
    private let other = try! HanlinConversationNamespace(app: "navon", account: "a", workspace: "w", space: "other")
    private let sourceID = UUID()
    private let anchor = UUID()
    private let key = UUID()

    private func request(_ revision: UInt64 = 3, message: UUID? = nil) -> HanlinConversationForkRequest {
        .init(namespace: scope, sourceID: sourceID, sourceRevision: revision,
              userMessageID: message ?? anchor, requestID: key)
    }

    private var source: HanlinSharedConversationSummary {
        .init(conversationID: sourceID, origin: scope, title: "Test", createdAt: .now,
              updatedAt: .now, revision: 3, messageCount: 3, memberships: [])
    }

    private var history: [HanlinSharedConversationMessage] {
        let attachment = HanlinSharedAttachment(id: UUID(), sha256: String(repeating: "0", count: 64),
                                               byteCount: 1, fileName: "a", mediaType: "text/plain")
        return [
            .init(id: UUID(), namespace: scope, role: .tool, createdAt: .now, text: "result",
                  attachments: [attachment], executionReferences: [.init(runID: UUID(), sequence: 1)],
                  legacyPayload: Data([1]), legacyMediaType: "application/json"),
            .init(id: anchor, namespace: scope, role: .user, createdAt: .now, text: "fork", attachments: [attachment]),
            .init(id: UUID(), namespace: scope, role: .assistant, createdAt: .now, text: "excluded")
        ]
    }

    @Test func freshIdentitiesIndependentBlobsAndInertToolHistory() throws {
        let rows = history
        let plan = try request().prepare(in: scope, source: source, history: rows)
        #expect(plan.targetNamespace == scope)
        #expect(plan.messages.allSatisfy { $0.namespace == scope })
        #expect(plan.receipt.targetID != sourceID)
        #expect(plan.messages.map(\.text) == ["result", "fork"])
        #expect(Set(plan.messages.map(\.id)).isDisjoint(with: rows.map(\.id)))
        #expect(Set(plan.messages.map(\.id)).count == 2)
        #expect(plan.messages.allSatisfy { $0.executionReferences.isEmpty && $0.legacyPayload == nil })
        let original = try #require(rows.first?.attachments.first)
        let copies = plan.messages.flatMap(\.attachments)
        #expect(Set(copies.map(\.id)).count == 2)
        #expect(copies.allSatisfy { $0.id != original.id && $0.sha256 == original.sha256 })
        #expect(copies.allSatisfy { plan.sourceAttachmentByTargetID[$0.id] == original.id })
    }

    @Test func conversationSpaceComesFromSingleDestinationAndReplayStaysSourceScoped() throws {
        let rows = history
        var resolved: [UUID] = []
        let plan = try request().prepare(in: scope, source: source, history: rows) { id in
            resolved.append(id)
            return try namespace(id)
        }
        let target = plan.receipt.targetID
        #expect(resolved == [target])
        #expect(target != sourceID)
        #expect(try plan.targetNamespace == namespace(target))
        #expect(plan.messages.allSatisfy { $0.namespace == plan.targetNamespace })
        #expect(rows.allSatisfy { $0.namespace == scope })
        #expect(try request().replay(plan.receipt, in: scope) == target)
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().replay(plan.receipt, in: plan.targetNamespace)
        }
    }

    @Test func rejectForeignAccountAndWrongConversationSpace() throws {
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: scope, source: source, history: history) { id in
                try namespace(id, account: "foreign")
            }
        }
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: scope, source: source, history: history) { _ in scope }
        }
    }

    @Test func durableReceiptBindsRetryToOriginalIntent() throws {
        let receipt = try request().prepare(in: scope, source: source, history: history).receipt
        let data = try JSONEncoder().encode(receipt)
        let stored = try JSONDecoder().decode(HanlinConversationForkReceipt.self, from: data)
        #expect(try request().replay(stored, in: scope) == receipt.targetID)
        #expect(throws: HanlinConversationForkError.requestConflict) { try request(4).replay(stored, in: scope) }
        #expect(throws: HanlinConversationForkError.requestConflict) {
            try request(message: UUID()).replay(stored, in: scope)
        }
        #expect(throws: HanlinConversationForkError.wrongNamespace) { try request().replay(stored, in: other) }
    }

    @Test func rejectStalePartialAmbiguousOrForeignInput() throws {
        let rows = history
        #expect(throws: HanlinConversationForkError.staleSource) {
            try request(2).prepare(in: scope, source: source, history: rows)
        }
        #expect(throws: HanlinConversationForkError.invalidHistory) {
            try request().prepare(in: scope, source: source, history: Array(rows.dropFirst()))
        }
        #expect(throws: HanlinConversationForkError.invalidHistory) {
            try request().prepare(in: scope, source: source, history: [rows[0], rows[1], rows[1]])
        }
        for id in [rows[0].id, rows[2].id, UUID()] {
            #expect(throws: HanlinConversationForkError.invalidUserMessage) {
                try request(message: id).prepare(in: scope, source: source, history: rows)
            }
        }
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: other, source: source, history: rows)
        }
        var mixed = rows
        mixed[0] = .init(id: UUID(), namespace: other, role: .user, createdAt: .now, text: "foreign")
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: scope, source: source, history: mixed)
        }
    }
}
