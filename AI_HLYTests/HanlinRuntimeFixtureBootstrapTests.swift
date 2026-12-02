import Foundation
import SwiftData
import Testing
@testable import AI_Hanlin

/// Run this suite alone in a fresh disposable simulator test host, with
/// parallel testing disabled and all acceptance modes disabled at launch.
/// The test scopes process-wide fixture flags only after the host has started.
@MainActor
@Suite("Classic runtime fixture bootstrap", .serialized)
struct HanlinRuntimeFixtureBootstrapTests {
    @Test
    func repeatedClassicPreloadPreservesRetainedCanvasDraftAndNewConversation() throws {
        try withClassicFixtureEnvironment {
            let schema = AppDataManager.schema
            let configuration = ModelConfiguration(
                "HanlinRuntimeFixtureBootstrap-\(UUID().uuidString)",
                schema: schema, isStoredInMemoryOnly: true,
                groupContainer: .none, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = container.mainContext
            context.autosaveEnabled = false
            let manager = AppDataManager(modelContainer: container)

            try #require(AgentRuntimeUIAcceptanceProvider.isEnabled)
            try #require(AgentRuntimeUIAcceptanceProvider.phase2StoreID == nil)
            // The original bootstrap registers this protocol. A dedicated fresh
            // host is required so this cleanup never removes another test's owner.
            defer { URLProtocol.unregisterClass(AgentRuntimeUIAcceptanceURLProtocol.self) }
            manager.preloadDataIfNeeded()

            let seededRows = try context.fetch(FetchDescriptor<ChatRecords>())
            try #require(seededRows.count == 1, "The original classic fixture must seed exactly one conversation")
            let retained = try #require(seededRows.first)
            let originalID = try #require(retained.id)
            let originalIdentity = retained.persistentModelID
            let originalCanvas = try #require(retained.canvas)
            #expect(retained.name == AgentRuntimeUIAcceptanceProvider.chatName)
            #expect(originalCanvas.title == "Canvas runtime acceptance")
            #expect(originalCanvas.content == "print('CANVAS_LOCAL_RESULT_' + str(6 * 7))")
            #expect(originalCanvas.type == "python")
            #expect(originalCanvas.history == [originalCanvas.content])
            #expect(originalCanvas.index == 0)

            let originalTranscript = try transcriptSnapshot(retained)
            try #require(originalTranscript.count == 12, "Use the original long-transcript fixture")
            #expect(originalTranscript.allSatisfy { $0.role == "assistant" })
            #expect(originalTranscript.last?.text == "POST149101_SCROLL_LAST")
            let draft = "UNSENT_RUNTIME_FIXTURE_DRAFT — טיוטה מקורית"
            retained.input = draft
            try context.save()

            // A later SDK/lifecycle preload must preserve the already-held row.
            manager.preloadDataIfNeeded()
            try assertRetainedOriginal(retained, id: originalID, identity: originalIdentity,
                canvas: originalCanvas, draft: draft, transcript: originalTranscript, in: context)

            let models = try context.fetch(FetchDescriptor<AllModels>())
            try #require(models.count == 1)
            let model = try #require(models.first)
            try #require(model.name == AgentRuntimeUIAcceptanceProvider.modelName)
            let modelID = model.id
            let title = "Conversation created after fixture bootstrap"
            let created = try HanlinConversationCreation.create(
                in: context, title: title, modelID: modelID)
            let createdID = try #require(created.id)
            let createdIdentity = created.persistentModelID
            #expect(createdID != originalID)

            // The same original creation path must not be erased by another preload.
            manager.preloadDataIfNeeded()
            try assertRetainedOriginal(retained, id: originalID, identity: originalIdentity,
                canvas: originalCanvas, draft: draft, transcript: originalTranscript, in: context)

            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let storedCreated = try requireStoredRecord(
                id: createdID, identity: createdIdentity, in: reader)
            #expect(storedCreated.name == title)
            #expect(storedCreated.selectedModelID == modelID)
            #expect(storedCreated.messages?.isEmpty ?? true)
            try #require(!created.isDeleted && created.modelContext === context)
            #expect(created.persistentModelID == createdIdentity)
            #expect(created.id == createdID && created.name == title)
            let finalRows = try reader.fetch(FetchDescriptor<ChatRecords>())
            #expect(finalRows.count == 2)
            #expect(Set(finalRows.compactMap(\.id)) == Set([originalID, createdID]))
        }
    }

    private struct TranscriptRow: Equatable {
        let id: UUID
        let identity: PersistentIdentifier
        let role: String?
        let text: String?
        let timestamp: Date
    }

    private func transcriptSnapshot(_ record: ChatRecords) throws -> [TranscriptRow] {
        let messages = try #require(record.messages)
        return messages.map {
            TranscriptRow(id: $0.id, identity: $0.persistentModelID,
                role: $0.role, text: $0.text, timestamp: $0.timestamp)
        }.sorted { $0.timestamp < $1.timestamp }
    }

    private func requireStoredRecord(
        id: UUID, identity: PersistentIdentifier, in reader: ModelContext
    ) throws -> ChatRecords {
        let identifier: UUID? = id
        let descriptor = FetchDescriptor<ChatRecords>(
            predicate: #Predicate { $0.id == identifier })
        let rows = try reader.fetch(descriptor)
        // Check the durable original ID before touching any retained model.
        // Legacy reset/reseed must report this failure, not a deleted-model trap.
        try #require(rows.count == 1, "Repeated bootstrap deleted or replaced the original conversation")
        let stored = try #require(rows.first)
        try #require(stored.persistentModelID == identity, "The original persistent identity must survive")
        return stored
    }

    private func assertRetainedOriginal(
        _ retained: ChatRecords, id: UUID, identity: PersistentIdentifier,
        canvas: CanvasData, draft: String, transcript: [TranscriptRow], in context: ModelContext
    ) throws {
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        let stored = try requireStoredRecord(id: id, identity: identity, in: reader)
        #expect(stored.name == AgentRuntimeUIAcceptanceProvider.chatName)
        #expect(stored.canvas == canvas)
        #expect(stored.input == draft)
        let storedTranscript = try transcriptSnapshot(stored)
        #expect(storedTranscript == transcript)
        try #require(!retained.isDeleted && retained.modelContext === context)
        #expect(retained.persistentModelID == identity)
        #expect(retained.id == id)
        #expect(retained.canvas == canvas)
        #expect(retained.input == draft)
    }

    private func withClassicFixtureEnvironment(_ body: () throws -> Void) throws {
        // A pre-enabled host may already have mounted fixture rows or registered
        // the protocol. Reject that admission before changing shared state.
        try #require(!AgentRuntimeUIAcceptanceProvider.isEnabled,
            "Start a fresh dedicated host with classic acceptance disabled")
        try #require(!AgentRuntimeUIAcceptanceProvider.isLiveProviderEnabled)
        try #require(!HanlinNativeA2UIAcceptanceProvider.isEnabled)
        let overrides: [(key: String, value: String)] = [
            (AgentRuntimeUIAcceptanceProvider.environmentKey, "1"),
            (AgentRuntimeUIAcceptanceProvider.skillsEnvironmentKey, "0"),
            (AgentRuntimeUIAcceptanceProvider.dockFixturesEnvironmentKey, "0"),
            (AgentRuntimeUIAcceptanceProvider.webSearchPresentationEnvironmentKey, "0"),
            ("HANLIN_LIVE_GEMINI_ACCEPTANCE", "0"),
            (HanlinNativeA2UIAcceptanceProvider.environmentKey, "0"),
            ("HANLIN_PHASE2_STORE_ID", "not-a-uuid"),
            ("HANLIN_CANVAS_ACCEPTANCE_FIXTURES", "1"),
            ("HANLIN_SCROLL_BOTTOM_ACCEPTANCE_FIXTURE", "1"),
            ("HANLIN_EMBEDDED_FALLBACK_FIXTURE", "0"),
            ("HANLIN_CONTEXTUAL_TEXT_ACCEPTANCE", "0"),
            ("HANLIN_SOURCES_SHEET_ACCEPTANCE_COUNT", "0"),
        ]
        let previous = overrides.map { entry in
            (key: entry.key, value: getenv(entry.key).map { String(cString: $0) })
        }
        defer {
            for entry in previous.reversed() {
                let result: Int32
                if let value = entry.value {
                    result = setenv(entry.key, value, 1)
                } else {
                    result = unsetenv(entry.key)
                }
                #expect(result == 0, "Restore every scoped fixture environment value")
            }
        }
        for entry in overrides {
            let result = setenv(entry.key, entry.value, 1)
            try #require(result == 0, "Install the scoped original fixture environment")
        }
        try body()
    }
}
