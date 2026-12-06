import AppIntents
import Foundation
import HanlinPlatformContracts
import Testing
import UniformTypeIdentifiers
@testable import AI_Hanlin

@Suite("Ask Hanlin Shortcuts")
struct HanlinAskShortcutsTests {
    @Test func responseUsesOnlyTheAdmittedAssistantTurn() throws {
        let conversation = UUID(), first = UUID(), last = UUID(), group = UUID(), model = UUID()
        let rows: [HanlinConversationMessageSnapshot] = [
            .init(id: UUID(), text: "Earlier answer", modelName: "old-model"),
            .init(id: first, text: "תשובה", reasoning: "private reasoning",
                  modelName: "actual-model", groupID: group, timestamp: .init(timeIntervalSince1970: 1)),
            .init(id: UUID(), role: "tool", text: "tool output", modelName: "actual-model", groupID: group),
            .init(id: last, text: "答案", modelName: "actual-model", groupID: group,
                  timestamp: .init(timeIntervalSince1970: 2))
        ]
        let result = try HanlinAskResultEnvelope.completed(conversationID: conversation,
            responseRowID: first, modelRecordID: model, agentID: nil, state: .completed, rows: rows)
        #expect(result.response == "תשובה\n\n答案")
        #expect(result.messages.map(\.id) == [first, last])
        #expect(result.conversationID == conversation && result.modelRecordID == model)
        #expect(result.modelID == "actual-model")
        #expect(result.status == .success)
    }

    @Test(arguments: [
        HanlinConversationControllerState.preparing, .streaming, .cancelled, .failed("Actual provider failure")
    ])
    func incompleteOrCancelledRunsNeverBecomeSuccess(state: HanlinConversationControllerState) throws {
        let row = HanlinConversationMessageSnapshot(id: UUID(), text: "Partial answer", modelName: "actual-model")
        #expect(throws: HanlinAskError.self) {
            try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: row.id,
                modelRecordID: UUID(), agentID: nil, state: state, rows: [row])
        }
    }

    @Test func resultRequiresTheActualAdmittedRowAndModel() throws {
        let row = HanlinConversationMessageSnapshot(id: UUID(), text: "Unrelated answer", modelName: "actual-model")
        #expect(throws: HanlinAskError.self) {
            try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: UUID(),
                modelRecordID: UUID(), agentID: nil, state: .completed, rows: [row])
        }
        let missingModel = HanlinConversationMessageSnapshot(id: UUID(), text: "Answer without routing identity")
        #expect(throws: HanlinAskError.self) {
            try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: missingModel.id,
                modelRecordID: UUID(), agentID: nil, state: .completed, rows: [missingModel])
        }
    }

    @Test func finishPreservesTheActualAnswerAndVersionedJSON() throws {
        let row = HanlinConversationMessageSnapshot(id: UUID(), text: "שלום 世界 👋",
            nativeUIBlocksJSON: #"{"source":"actual retained payload"}"#,
            presentationSnapshot: Data([0, 1, 127, 255]), modelName: "original-routing")
        var result = try HanlinAskResultEnvelope.completed(conversationID: UUID(), responseRowID: row.id,
            modelRecordID: UUID(), agentID: UUID(), state: .completed, rows: [row])
        let successful = result
        result.status = .finish
        #expect(result.response == successful.response)
        #expect(result.conversationID == successful.conversationID)
        #expect(result.messages == successful.messages && result.agentID == successful.agentID)
        #expect(try JSONDecoder().decode(HanlinAskResultEnvelope.self, from: result.jsonData()) == result)
        let entity = try HanlinAskResponseEntity(result)
        #expect(entity.status == "finish" && entity.schemaVersion == 1)
        #expect(entity.response == result.response)
        #expect(try JSONDecoder().decode(HanlinAskResultEnvelope.self,
            from: Data(entity.responseJSON.utf8)) == result)
    }

    @Test func storedCapabilitySelectionCannotResolveANewerRevision() {
        let original = HanlinCapabilityReference(kind: .skill, sourceID: "מקור", capabilityID: "a:b", revision: "r1")
        var updated = original
        updated.revision = "r2"
        #expect(original.id == updated.id)
        #expect(HanlinAskCapabilityEntity.selectionID(original) != HanlinAskCapabilityEntity.selectionID(updated))
        updated.revision = nil
        let absent = HanlinAskCapabilityEntity.selectionID(updated)
        updated.revision = ""
        #expect(absent != HanlinAskCapabilityEntity.selectionID(updated))
    }

    @Test func documentsSurviveTheOSInputAndUnadmittedCleanupPreservesTheSource() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        let input = directory.appendingPathComponent("שאלה.txt")
        let bytes = Data("Actual Shortcuts input — שלום 世界".utf8)
        try bytes.write(to: input)
        let prepared = try HanlinAskPreparedFiles.prepare([IntentFile(fileURL: input, type: .plainText)])
        defer { prepared.discardUnadmitted() }
        let copied = try #require(prepared.documents.first)
        #expect(copied != input && copied.lastPathComponent == input.lastPathComponent)
        #expect(try Data(contentsOf: copied) == bytes)
        try manager.removeItem(at: input)
        #expect(try Data(contentsOf: copied) == bytes)
        try bytes.write(to: input)
        prepared.discardUnadmitted()
        #expect(!manager.fileExists(atPath: copied.path))
        #expect(try Data(contentsOf: input) == bytes)
    }


    @Test func systemPreviewKeepsOnlyAdmittedSnapshotsAndOriginalCitationIdentity() throws {
        let current = UUID(), group = UUID(), model = UUID()
        let row = HanlinConversationMessageSnapshot(id: current, text: "Actual answer",
            nativeUIBlocksJSON: #"{"original":"payload"}"#,
            agentRunJSON: "invalid legacy value",
            presentationSnapshot: Data([4, 5, 6]), modelName: "actual-model", groupID: group)
        let other = HanlinConversationMessageSnapshot(id: UUID(), text: "Earlier answer",
            modelName: "old-model")
        let tool = HanlinConversationMessageSnapshot(id: UUID(), role: "tool",
            text: "Private tool output", modelName: "actual-model", groupID: group)
        let value = try HanlinAskCompletedResponse.completed(conversationID: UUID(),
            responseRowID: current, modelRecordID: model, agentID: nil,
            state: .completed, rows: [other, tool, row])
        #expect(value.messages.map(\.id) == [current])
        #expect(value.messages.first?.nativeUIBlocksJSON == row.nativeUIBlocksJSON)
        #expect(value.messages.first?.presentationSnapshot == row.presentationSnapshot)
        #expect(value.output.response == "Actual answer")
        let citations = HanlinAskCompletedResponse.citations(for: row)
        #expect(citations.messageID == current && citations.isComplete)
        #expect(citations.sources.isEmpty)
        let encoded = String(decoding: try value.output.jsonData(), as: UTF8.self)
        #expect(!encoded.contains("Private tool output") && !encoded.contains("Earlier answer"))
        #expect(!encoded.contains("invalid legacy value"))
    }

    @Test func imageInputKeepsItsBytesAndDoesNotCreateDocumentStorage() throws {
        let bytes = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg==")!
        let prepared = try HanlinAskPreparedFiles.prepare([IntentFile(data: bytes, filename: "pixel.png", type: .png)])
        #expect(prepared.images == [bytes])
        #expect(prepared.documents.isEmpty && prepared.directory == nil)
    }
}
