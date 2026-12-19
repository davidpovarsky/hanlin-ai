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

    @Test func assistantAndToolBoundariesKeepOnlyInertInclusivePrefix() throws {
        let original = history
        let rows = [original[1], original[0], original[2]]
        for index in [1, 2] {
            let fork = HanlinConversationForkRequest(namespace: scope, sourceID: sourceID, sourceRevision: 3,
                                                     messageID: rows[index].id, requestID: key)
            let plan = try fork.prepare(in: scope, source: source, history: rows) { try namespace($0) }
            #expect(plan.messages.map(\.role) == rows[...index].map(\.role))
            #expect(plan.messages.map(\.text) == rows[...index].map(\.text))
            #expect(plan.messages.allSatisfy { $0.namespace == plan.targetNamespace })
            #expect(plan.targetNamespace != scope)
            #expect(Set(plan.messages.map(\.id)).isDisjoint(with: rows.map(\.id)))
            #expect(plan.messages.allSatisfy { $0.executionReferences.isEmpty && $0.legacyPayload == nil })
            let data = try JSONEncoder().encode(plan.receipt)
            let receipt = try JSONDecoder().decode(HanlinConversationForkReceipt.self, from: data)
            #expect(try request(message: rows[index].id).replay(receipt, in: scope) == plan.receipt.targetID)
            #expect(throws: HanlinConversationForkError.requestConflict) {
                try request().replay(receipt, in: scope)
            }
        }
    }

    @Test(arguments: ["search", "error", "information"])
    func displayPrefixSurvivesReopenWithoutExecutableFields(_ role: String) throws {
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let date = Date(timeIntervalSince1970: 12345)
        let text = "ראיה 🧪 " + role
        let engine: String? = role == "search" ? "provider-name" : nil
        let media = "application/vnd.hanlin.legacy-message+json;version=1"
        var fields = try ["role": encoder.encode(role), "text": encoder.encode(text),
            "timestamp": encoder.encode(date), "reasoning": encoder.encode(""),
            "searchEngine": encoder.encode(engine), "agentRunJSON": encoder.encode("never copy"),
            "capabilityAttachments": encoder.encode("never copy")]
        var rows = history
        let id = UUID()
        func original() throws -> HanlinSharedConversationMessage {
            .init(id: id, namespace: scope, role: .system, createdAt: date, text: text,
                legacyPayload: try encoder.encode(fields), legacyMediaType: media)
        }
        rows[0] = try original()
        #expect(throws: HanlinConversationForkError.invalidUserMessage) {
            try request(message: id).prepare(in: scope, source: source, history: rows)
        }
        for _ in 0..<2 {
            let plan = try request().prepare(in: scope, source: source, history: rows)
            let copied = try decoder.decode(HanlinSharedConversationMessage.self, from: encoder.encode(plan.messages[0]))
            #expect(copied.id != rows[0].id && copied.text.utf8.elementsEqual(text.utf8))
            #expect(copied.role == .system && copied.legacyMediaType == media && copied.executionReferences.isEmpty)
            let bytes = try #require(copied.legacyPayload)
            let result = try decoder.decode([String: Data].self, from: bytes)
            #expect(Set(result.keys) == ["role", "text", "reasoning", "timestamp", "searchEngine", "forkDisplayOnly"])
            #expect(try decoder.decode(Bool.self, from: #require(result["forkDisplayOnly"])))
            #expect(try decoder.decode(String.self, from: #require(result["role"])) == role)
            #expect(try decoder.decode(String?.self, from: #require(result["searchEngine"])) == engine)
            rows[0] = copied
        }
        var forged = rows
        forged[1] = .init(id: anchor, namespace: scope, role: .user, createdAt: date, text: text,
            legacyPayload: rows[0].legacyPayload, legacyMediaType: media)
        #expect(throws: HanlinConversationForkError.invalidHistory) {
            try request().prepare(in: scope, source: source, history: forged)
        }
        fields["text"] = try encoder.encode("mismatch")
        rows[0] = try original()
        #expect(throws: HanlinConversationForkError.invalidHistory) {
            try request().prepare(in: scope, source: source, history: rows)
        }
    }

    @Test func opaqueSystemPrefixFallsBackButMalformedDisplayMarkersFail() throws {
        let media = "application/vnd.hanlin.legacy-message+json;version=1"
        func copy(_ payload: Data) throws -> HanlinSharedConversationMessage {
            var rows = history
            rows[0] = .init(id: UUID(), namespace: scope, role: .system, createdAt: .now, text: "legacy",
                            legacyPayload: payload, legacyMediaType: media)
            return try request().prepare(in: scope, source: source, history: rows).messages[0]
        }
        for payload in [Data([1]), Data("{}".utf8), Data(#"{"role":"AA=="}"#.utf8)] {
            let copied = try copy(payload)
            #expect(copied.role == .system && copied.text == "legacy")
            #expect(copied.legacyPayload == nil && copied.legacyMediaType == nil)
        }
        for json in [#"{"forkDisplayOnly":true}"#, #"{"forkDisplayOnly":"dHJ1ZQ=="}"#] {
            #expect(throws: HanlinConversationForkError.invalidHistory) {
                try copy(Data(json.utf8))
            }
        }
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
        var system = rows
        system[2] = .init(id: rows[2].id, namespace: scope, role: .system, createdAt: .now, text: "system")
        for id in [rows[2].id, UUID()] {
            #expect(throws: HanlinConversationForkError.invalidUserMessage) {
                try request(message: id).prepare(in: scope, source: source, history: system)
            }
        }
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: other, source: source, history: rows)
        }
        var mixed = rows
        mixed[2] = .init(id: UUID(), namespace: other, role: .assistant, createdAt: .now, text: "foreign")
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: scope, source: source, history: mixed)
        }
        mixed = rows
        mixed[0] = .init(id: UUID(), namespace: other, role: .user, createdAt: .now, text: "foreign")
        #expect(throws: HanlinConversationForkError.wrongNamespace) {
            try request().prepare(in: scope, source: source, history: mixed)
        }
    }
}
