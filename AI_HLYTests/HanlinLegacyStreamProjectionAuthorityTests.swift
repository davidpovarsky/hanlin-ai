import Foundation
import HanlinHostContracts
import HanlinLocalization
import HanlinPersistenceAdapters
import SwiftData
import Testing
@testable import AI_Hanlin

@Model
private final class LegacyProjectionForeignEntity {
    var text: String
    init(text: String) { self.text = text }
}

/// Original SwiftData rows, the original projection/Canvas body, and the real
/// PR29 SQLite fence. These fixtures use the SAME authority admission body;
/// they do not install or reset the process-global application runtime.
@MainActor
@Suite("Original stream projection legacy writer authority", .serialized)
struct HanlinLegacyStreamProjectionAuthorityTests {
    private struct SyntheticFailure: LocalizedError {
        var errorDescription: String? { "Synthetic original provider failure" }
    }

    private struct Stored: Equatable {
        struct Message: Equatable {
            let id: UUID
            let role: String?
            let text: String?
            let reasoning: String?
            let showCanvas: Bool?
            let modelFinishReason: String?
        }
        let title: String?
        let canvasID: UUID?
        let canvasContent: String?
        let canvasHistory: [String]?
        let messages: [Message]
    }

    @MainActor
    private final class Fixture {
        let container: ModelContainer
        let context: ModelContext
        let original: ChatRecords
        let assistant: ChatMessages
        let foreign: ChatRecords
        let foreignMessage: ChatMessages
        let foreignEntity: LegacyProjectionForeignEntity
        let authority: HanlinApplicationLegacyWriteAuthority
        let configuration: HanlinApplicationConfiguration
        let namespace: HanlinConversationNamespace
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let sqlite: HanlinSQLiteConversationStore
        var sourceIsCurrent = true

        init(directory: URL) throws {
            let authority = HanlinApplicationLegacyWriteAuthority()
            let configuration = HanlinApplicationConfiguration(appIdentifier: "projection-writer-fixture",
                accountIdentifier: "fixture-account", workspaceIdentifier: "fixture-workspace",
                storage: .inMemory, legacyWriteAuthority: authority)
            let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self, LegacyProjectionForeignEntity.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            context.autosaveEnabled = false
            let original = ChatRecords(id: UUID(), name: "Original conversation", type: "chat")
            let assistant = ChatMessages(role: "assistant", text: "Original answer", reasoning: "Original reasoning", record: original)
            let foreign = ChatRecords(id: UUID(), name: "Foreign conversation", type: "chat")
            let foreignMessage = ChatMessages(role: "user", text: "Foreign message", record: foreign)
            let foreignEntity = LegacyProjectionForeignEntity(text: "Other host data")
            context.insert(original); context.insert(assistant)
            context.insert(foreign); context.insert(foreignMessage); context.insert(foreignEntity)
            original.messages = [assistant]; foreign.messages = [foreignMessage]
            try context.save()
            let namespace = try configuration.namespace(conversationID: original.id!, temporary: false)
            let hostContext = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
            let access = try HanlinSharedConversationAccess(verifiedContext: hostContext, isTemporary: false, isPrivate: false)
            self.container = container; self.context = context
            self.original = original; self.assistant = assistant
            self.foreign = foreign; self.foreignMessage = foreignMessage; self.foreignEntity = foreignEntity
            self.authority = authority; self.configuration = configuration
            self.namespace = namespace; self.hostContext = hostContext; self.access = access
            sqlite = try HanlinSQLiteConversationStore(directory: directory, access: access)
        }

        @discardableResult
        func admit() async throws -> HanlinLegacyWritePermit {
            try await authority.admitLegacyWrite(for: original.id!, sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: sqlite, access: access) { [weak self] in
                    guard let self, sourceIsCurrent else { throw HanlinHostError.staleContext }
                }
        }

        func scope() -> HanlinApplicationLegacyWriteAuthority.MutationScope {
            authority.capturedScope(for: original, in: context)
        }

        func projection(scope: HanlinApplicationLegacyWriteAuthority.MutationScope? = nil,
                        lease: HanlinConversationRunLease? = nil) -> HanlinConversationStreamProjection {
            let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "fixture")
            return HanlinConversationStreamProjection(record: original, context: context,
                messages: [assistant], assistant: assistant, coordinator: coordinator, lease: lease,
                legacyWriteScope: scope ?? self.scope())
        }

        func stored(_ record: ChatRecords) throws -> Stored {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = record.id
            let matches = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            #expect(matches.count == 1)
            let row = try #require(matches.first)
            return withExtendedLifetime(reader) {
                Stored(title: row.name, canvasID: row.canvas?.id, canvasContent: row.canvas?.content,
                    canvasHistory: row.canvas?.history,
                    messages: (row.messages ?? []).sorted { $0.id.uuidString < $1.id.uuidString }.map {
                        .init(id: $0.id, role: $0.role, text: $0.text, reasoning: $0.reasoning,
                            showCanvas: $0.showCanvas, modelFinishReason: $0.modelFinishReason)
                    })
            }
        }
    }

    private func withFixture(_ operation: (Fixture) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HanlinLegacyProjection-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try Fixture(directory: directory)
        defer { fixture.authority.invalidate() }
        try await operation(fixture)
    }

    private func originalError(_ error: Error) -> Error {
        if let canvasError = error as? CanvasServiceError, case .saveFailed(let underlying) = canvasError {
            return originalError(underlying)
        }
        return error
    }

    private func rejects(_ expected: HanlinHostError, _ operation: () throws -> Void) {
        do { try operation(); Issue.record("Original writer unexpectedly accepted a denied operation") }
        catch { #expect((originalError(error) as? HanlinHostError) == expected) }
    }

    @Test(arguments: [true, false])
    func terminalWarningPreservesPartialTextAndFilteredPriority(_ filtered: Bool) async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let foreignBefore = try fixture.stored(fixture.foreign)
            let projection = fixture.projection()
            let expectedText = "Original answer plus preserved partial שלום🙂"
            projection.consume(StreamData(content: " plus preserved partial שלום🙂"))
            let warning = try #require(APIManager.completedSDKWarning(
                reason: "length", wasContentFiltered: filtered))
            let expectedMarker = filtered ? "content-filter" : "length"
            #expect(!APIManager.rejectsSDKTerminalReason("length", wasContentFiltered: filtered))
            #expect(warning.errorInfo == expectedMarker)
            projection.consume(warning)
            projection.consume(warning)
            try projection.finish()

            let notices = projection.messages.filter { $0.role == "information" }
            #expect(notices.count == 1)
            let notice = try #require(notices.first)
            let expectedNotice = filtered
                ? String(localized: "The provider stopped this response because of its content filtering policy. The partial answer is saved.", bundle: HanlinLocalization.bundle)
                : String(localized: "The answer reached the configured output limit. The partial answer is saved. Choose Continue to keep going.", bundle: HanlinLocalization.bundle)
            #expect(notice.text == expectedNotice)
            #expect(fixture.assistant.modelFinishReason == expectedMarker)
            #expect(fixture.assistant.text == expectedText)
            #expect(fixture.assistant.reasoning == "Original reasoning")
            let stored = try fixture.stored(fixture.original)
            #expect(stored.messages.first { $0.id == fixture.assistant.id }?.text == expectedText)
            #expect(stored.messages.first { $0.id == fixture.assistant.id }?.modelFinishReason == expectedMarker)
            #expect(try fixture.stored(fixture.foreign) == foreignBefore)
            #expect(projection.completionStatus == "completed" && !fixture.context.hasChanges)
        }
    }

    @Test(arguments: ["other", "error", "failed", "unknown", ""])
    func filteredTerminalAdmissionKeepsUnfilteredRejections(_ reason: String) {
        #expect(!APIManager.rejectsSDKTerminalReason(reason, wasContentFiltered: true))
        #expect(APIManager.rejectsSDKTerminalReason(reason, wasContentFiltered: false))
    }

    enum Write: CaseIterable, Sendable, Equatable {
        case streamText, streamCanvas, finish, failure, cancellation, cancellationReceipt, canvasDirect
    }

    @Test(arguments: Write.allCases, [false, true])
    func preparedOrReadmittedGenerationRejectsEveryCapturedProjectionWrite(_ write: Write,
                                                                         _ readmit: Bool) async throws {
        try await withFixture { fixture in
            let permit = try await fixture.admit()
            let scope = fixture.scope()
            let projection = fixture.projection(scope: scope)
            let before = try fixture.stored(fixture.original)
            let prepared = try await fixture.sqlite.prepareLegacyCutover(permit, migrationID: "projection-original-generation")
            if readmit {
                try await fixture.sqlite.cancelUnimportedLegacyCutover(prepared, origin: fixture.namespace)
                try await fixture.admit()
            }
            let canvas = CanvasServices.createCanvasData(title: "Denied Canvas", content: "Must not be saved")
            switch write {
            case .streamText: projection.consume(StreamData(content: "Late text must not be applied"))
            case .streamCanvas: projection.consume(StreamData(canvas_info: canvas))
            case .finish: rejects(.staleContext) { try projection.finish() }
            case .failure: projection.fail(SyntheticFailure())
            case .cancellation: projection.cancel()
            case .cancellationReceipt:
                var rows = [fixture.assistant]
                rejects(.staleContext) {
                    try HanlinConversationStreamProjection.appendCancellation(to: &rows,
                        record: fixture.original, context: fixture.context, legacyWriteScope: scope)
                }
                #expect(rows.count == 1)
            case .canvasDirect:
                rejects(.staleContext) {
                    _ = try CanvasServices.saveCanvas(canvas, to: fixture.original,
                        in: fixture.context, legacyWriteScope: scope)
                }
            }
            if write != .cancellationReceipt && write != .canvasDirect {
                rejects(.staleContext) { try projection.requireNoPersistenceFailure() }
                rejects(.staleContext) { try projection.finish() }
                #expect(projection.completionStatus == "failed")
                #expect(projection.messages.filter { $0 !== fixture.assistant }
                    .allSatisfy { $0.record == nil && $0.modelContext == nil })
            }
            #expect(fixture.assistant.text == "Original answer" && fixture.assistant.reasoning == "Original reasoning")
            #expect(fixture.original.canvas == nil && !fixture.context.hasChanges)
            #expect(try fixture.stored(fixture.original) == before)
        }
    }

    @Test
    func aScopeCapturedBeforeAdmissionCannotBorrowTheFirstPermit() async throws {
        try await withFixture { fixture in
            let projection = fixture.projection()
            try await fixture.admit()
            projection.consume(StreamData(content: "No original admission"))
            rejects(.staleContext) { try projection.finish() }
            #expect(fixture.assistant.text == "Original answer" && !fixture.context.hasChanges)
        }
    }

    enum ForeignChange: CaseIterable, Sendable { case conversation, message, hostEntity }

    @Test(arguments: ForeignChange.allCases)
    func unrelatedPendingModelsAreNeitherMutatedFlushedNorRolledBack(_ change: ForeignChange) async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let projection = fixture.projection()
            let originalBefore = try fixture.stored(fixture.original)
            let foreignBefore = try fixture.stored(fixture.foreign)
            switch change {
            case .conversation: fixture.foreign.name = "Unsaved foreign title"
            case .message: fixture.foreignMessage.text = "Unsaved foreign text"
            case .hostEntity: fixture.foreignEntity.text = "Unsaved host data"
            }
            let pending = Set(fixture.context.changedModelsArray.map { ObjectIdentifier($0) })
            projection.consume(StreamData(content: "Must not mutate the original row"))
            rejects(.unresolvedWrite) { try projection.finish() }
            #expect(fixture.assistant.text == "Original answer")
            #expect(Set(fixture.context.changedModelsArray.map { ObjectIdentifier($0) }) == pending)
            #expect(try fixture.stored(fixture.original) == originalBefore)
            #expect(try fixture.stored(fixture.foreign) == foreignBefore)
            switch change {
            case .conversation: #expect(fixture.foreign.name == "Unsaved foreign title")
            case .message: #expect(fixture.foreignMessage.text == "Unsaved foreign text")
            case .hostEntity: #expect(fixture.foreignEntity.text == "Unsaved host data")
            }
        }
    }

    @Test
    func canvasAndCompletionUseTheSameOriginalSaveTransaction() async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let projection = fixture.projection()
            let canvas = CanvasServices.createCanvasData(title: "Original Canvas", content: "Original Canvas content")
            projection.consume(StreamData(content: " plus admitted text"))
            projection.consume(StreamData(canvas_info: canvas))
            try projection.requireNoPersistenceFailure()
            let afterCanvas = try fixture.stored(fixture.original)
            #expect(afterCanvas.canvasID != nil && afterCanvas.canvasContent == "Original Canvas content")
            #expect(afterCanvas.canvasHistory == ["Original Canvas content"])
            #expect(afterCanvas.messages.first?.text == "Original answer plus admitted text")
            try projection.finish()
            let final = try fixture.stored(fixture.original)
            #expect(final.messages.first?.showCanvas == true)
            #expect(projection.completionStatus == "completed" && !fixture.context.hasChanges)
        }
    }

    @Test
    func freshProjectionWorksAfterExplicitCancelledPreparationAndReadmission() async throws {
        try await withFixture { fixture in
            let permit = try await fixture.admit()
            let old = fixture.projection()
            let prepared = try await fixture.sqlite.prepareLegacyCutover(permit, migrationID: "projection-reopen")
            try await fixture.sqlite.cancelUnimportedLegacyCutover(prepared, origin: fixture.namespace)
            try await fixture.admit()
            old.consume(StreamData(content: " Stale answer"))
            rejects(.staleContext) { try old.finish() }
            let current = fixture.projection()
            current.consume(StreamData(content: " Fresh answer"))
            try current.finish()
            #expect(try fixture.stored(fixture.original).messages.first?.text == "Original answer Fresh answer")
            #expect(current.completionStatus == "completed")
        }
    }

    @Test
    func firstDenialSurvivesContextRepairReadmissionAndTurnRevocation() async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let lease = try HanlinConversationRunLease.acquire(container: fixture.container, conversationID: fixture.original.id!)
            defer { lease.release() }
            let projection = fixture.projection(lease: lease)
            fixture.foreign.name = "Unsaved independent edit"
            projection.consume(StreamData(content: "Rejected text"))
            rejects(.unresolvedWrite) { try projection.requireNoPersistenceFailure() }
            // The fixture's own independent writer repairs only its foreign edit.
            fixture.foreign.name = "Foreign conversation"
            try fixture.context.save()
            try await fixture.admit()
            lease.revoke()
            rejects(.unresolvedWrite) { try projection.requireNoPersistenceFailure() }
            rejects(.unresolvedWrite) { try projection.finish() }
            #expect(fixture.assistant.text == "Original answer")
            #expect(projection.completionStatus == "failed" && !fixture.context.hasChanges)
        }
    }

    @Test
    func mutableDisplayRowsDoNotGrantAnotherConversationsWriteAuthority() async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let projection = fixture.projection()
            projection.messages.append(fixture.foreignMessage)
            let before = try fixture.stored(fixture.foreign)
            projection.consume(StreamData(content: "Must not mutate through an unrelated display row"))
            rejects(.staleContext) { try projection.requireNoPersistenceFailure() }
            #expect(fixture.assistant.text == "Original answer" && !fixture.context.hasChanges)
            #expect(try fixture.stored(fixture.foreign) == before)
        }
    }

    @Test
    func aPriorUnboundErrorNoticeDoesNotBlockOrBecomePartOfTheNextSavedTurn() async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let previous = fixture.projection()
            previous.appendPersistenceError(SyntheticFailure())
            let notice = try #require(previous.messages.last)
            #expect(notice !== fixture.assistant && notice.record == nil && notice.modelContext == nil)
            #expect(!fixture.context.hasChanges)
            let current = fixture.projection()
            current.messages = previous.messages
            current.consume(StreamData(content: " Next turn"))
            try current.finish()
            let stored = try fixture.stored(fixture.original)
            #expect(stored.messages.map(\.id) == [fixture.assistant.id])
            #expect(stored.messages.first?.text == "Original answer Next turn")
            #expect(notice.record == nil && notice.modelContext == nil)
        }
    }

    @Test
    func capturedDirectCanvasScopeUsesOriginalHistoryAndRejectsRevocation() async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            let scope = fixture.scope()
            var canvas = CanvasServices.createCanvasData(title: "Canvas", content: "First")
            canvas = try CanvasServices.saveCanvas(canvas, to: fixture.original,
                in: fixture.context, legacyWriteScope: scope)
            canvas.content = "Second"
            canvas = try CanvasServices.saveCanvas(canvas, to: fixture.original,
                in: fixture.context, legacyWriteScope: scope)
            #expect(canvas.history == ["First", "Second"] && canvas.index == 1)
            let before = try fixture.stored(fixture.original)
            fixture.sourceIsCurrent = false
            canvas.content = "Denied third"
            rejects(.staleContext) {
                _ = try CanvasServices.saveCanvas(canvas, to: fixture.original,
                    in: fixture.context, legacyWriteScope: scope)
            }
            #expect(try fixture.stored(fixture.original) == before)
            #expect(fixture.original.canvas?.content == "Second" && !fixture.context.hasChanges)
        }
    }
}
