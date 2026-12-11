import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPresentationKit
import HanlinRichUI
import SwiftData
import Testing
@testable import AI_Hanlin

/// The real original main-queue writer and real14c permits. These cases do
/// not install a process runtime, replace the dispatcher, or fake persistence.
@MainActor
@Suite("Original presentation snapshot writer", .serialized)
struct HanlinPresentationSnapshotWriteAuthorityTests {
    enum ClosedWriter: CaseIterable { case empty, expiredSource, replaced, invalidated }
    enum ChangedRow: CaseIterable { case reparented, replacedWithSameID }

    @MainActor
    private final class Fixture {
        let container: ModelContainer
        let context: ModelContext
        let conversationID: UUID
        let record: ChatRecords
        let message: ChatMessages
        let foreign: ChatRecords
        let foreignMessage: ChatMessages
        let authority: HanlinApplicationLegacyWriteAuthority
        let configuration: HanlinApplicationConfiguration
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let sqlite: HanlinSQLiteConversationStore
        let presentation: HanlinAppRichPresentation
        var sourceIsCurrent = true

        init(directory: URL) throws {
            let authority = HanlinApplicationLegacyWriteAuthority()
            let configuration = HanlinApplicationConfiguration(appIdentifier: "presentation-writer-fixture",
                accountIdentifier: "fixture-account", workspaceIdentifier: "fixture-workspace",
                storage: .inMemory, legacyWriteAuthority: authority)
            let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            context.autosaveEnabled = false
            let conversationID = UUID()
            let record = ChatRecords(id: conversationID, name: "Original conversation", type: "chat")
            let foreign = ChatRecords(id: UUID(), name: "Other conversation", type: "chat")
            let message = ChatMessages(role: "assistant", text: "Original answer", record: record)
            let foreignMessage = ChatMessages(role: "assistant", text: "Other answer", record: foreign)
            context.insert(record); context.insert(foreign)
            context.insert(message); context.insert(foreignMessage)
            record.messages = [message]; foreign.messages = [foreignMessage]
            try context.save()
            let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
            let hostContext = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
            let access = try HanlinSharedConversationAccess(verifiedContext: hostContext,
                isTemporary: false, isPrivate: false)
            let sqlite = try HanlinSQLiteConversationStore(directory: directory, access: access)
            let presentation = HanlinAppRichPresentation(legacyWriteAuthority: authority)
            self.authority = authority; self.configuration = configuration
            self.container = container; self.context = context; self.conversationID = conversationID
            self.record = record; self.foreign = foreign
            self.message = message; self.foreignMessage = foreignMessage
            self.hostContext = hostContext; self.access = access; self.sqlite = sqlite
            self.presentation = presentation
        }

        func admit() async throws {
            _ = try await authority.admitLegacyWrite(for: conversationID, sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: sqlite, access: access) { [weak self] in
                    guard let self, sourceIsCurrent else { throw HanlinHostError.staleContext }
                }
        }

        func state(for row: ChatMessages? = nil, temporary: Bool = false) throws -> MessageOpenUIStateStore {
            try #require(presentation.state(for: row ?? message, conversation: record,
                conversationID: conversationID, context: context, temporary: temporary))
        }

        func snapshotBytes(for id: UUID? = nil) throws -> Data? {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let messageID = id ?? message.id
            let rows = try reader.fetch(FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == messageID }))
            #expect(rows.count == 1)
            let row = try #require(rows.first)
            return withExtendedLifetime(reader) { row.presentationSnapshotData }
        }

        func assignmentBytes() throws -> Data? {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id: UUID? = conversationID
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            #expect(rows.count == 1)
            let row = try #require(rows.first)
            return withExtendedLifetime(reader) { row.presentationAssignmentData }
        }

        func foreignTitle() throws -> String? {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = foreign.id
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            let row = try #require(rows.first)
            return withExtendedLifetime(reader) { row.name }
        }
    }

    private func withFixture(_ body: (Fixture) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "HanlinPresentationWriter-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try Fixture(directory: directory)
        defer { fixture.authority.invalidate() }
        do { try await body(fixture) }
        catch {
            let failure = error
            try? await fixture.presentation.drainSnapshotWrites()
            throw failure
        }
        // Any explicitly asserted sticky rejection remains recorded; ensure
        // there is no unobserved queued writer before retiring this fixture.
        try? await fixture.presentation.drainSnapshotWrites()
    }

    private func requireDrainFailure(_ presentation: HanlinAppRichPresentation,
                                     _ expected: HanlinHostError) async {
        do {
            try await presentation.drainSnapshotWrites()
            Issue.record("The original Presentation writer reported a successful drain")
        } catch { #expect(error as? HanlinHostError == expected) }
        #expect(!presentation.hasPendingSnapshotWrites)
    }

    @Test func exactMotionVersionPersistsWithoutReinterpretingExistingMessage() async throws {
        try await withFixture { fixture in
            try await fixture.admit()
            fixture.presentation.select("hanlin.standard", conversation: fixture.record,
                conversationID: fixture.conversationID, context: fixture.context, temporary: false)
            let historical = try fixture.state()
            try await fixture.presentation.drainSnapshotWrites()
            let scope = fixture.authority.capturedScope(for: fixture.record, in: fixture.context)
            try scope.perform(on: fixture.record, in: fixture.context) { save in try save() }
            let originalSnapshot = try #require(try fixture.snapshotBytes())

            fixture.presentation.select(OpenUICatalogs.motionV2ProfileReference, conversation: fixture.record,
                conversationID: fixture.conversationID, context: fixture.context, temporary: false)
            let assignmentBytes = try #require(try fixture.assignmentBytes())
            let persisted = try JSONDecoder().decode(ConversationPresentationAssignment.self, from: assignmentBytes)
            #expect(persisted.profile == OpenUICatalogs.motionV2ProfileReference)
            let resolved = try fixture.presentation.profile(for: fixture.record,
                conversationID: fixture.conversationID)
            #expect(resolved.profile.reference == OpenUICatalogs.motionV2ProfileReference)
            #expect(resolved.catalogs.first?.componentNames.count == 76)
            #expect(resolved.renderTargets == [.swiftui])
            #expect(historical.profile.profile.reference == PresentationReference("hanlin.standard"))
            #expect(try fixture.snapshotBytes() == originalSnapshot)

            fixture.presentation.select(OpenUICatalogs.motionProfileReference, conversation: fixture.record,
                conversationID: fixture.conversationID, context: fixture.context, temporary: false)
            let legacy = try fixture.presentation.profile(for: fixture.record,
                conversationID: fixture.conversationID)
            #expect(legacy.profile.reference == OpenUICatalogs.motionProfileReference)
            #expect(legacy.catalogs.first?.componentNames.count == 73)
        }
    }

    @Test
    func initializationAndCoalescedEditsUseTheOriginalQueueAndExplicitDurableFlush() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            #expect(f.presentation.hasPendingSnapshotWrites)
            #expect(f.message.presentationSnapshotData == nil)
            try await f.presentation.drainSnapshotWrites()
            #expect(!f.presentation.hasPendingSnapshotWrites)
            let initialized = try #require(f.message.presentationSnapshotData)
            #expect(try f.snapshotBytes() == nil)
            #expect(f.context.hasChanges)
            let scope = f.authority.capturedScope(for: f.record, in: f.context)
            try scope.perform(on: f.record, in: f.context) { save in try save() }
            #expect(try f.snapshotBytes() == initialized && !f.context.hasChanges)

            state.set(.string("first"), for: "query")
            state.set(.string("latest"), for: "query")
            state.set(.string("sibling"), for: "other")
            #expect(f.presentation.hasPendingSnapshotWrites)
            #expect(try f.snapshotBytes() == initialized)
            try await f.presentation.drainSnapshotWrites()
            let bytes = try #require(try f.snapshotBytes())
            let saved = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
            #expect(saved.identity == state.identity)
            #expect(saved.values["query"] == .string("latest"))
            #expect(saved.values["other"] == .string("sibling"))
            #expect(!f.context.hasChanges && !f.presentation.hasPendingSnapshotWrites)
            #expect(try f.snapshotBytes(for: f.foreignMessage.id) == nil)
        }
    }

    @Test(arguments: ClosedWriter.allCases)
    func aQueuedSnapshotCannotAcquireReplacementAuthorityAndItsFailureRemains(_ failure: ClosedWriter) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let state = try f.state()
            state.set(.string("queued original edit"), for: "field")
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            await requireDrainFailure(f.presentation, .staleContext)
            #expect(f.message.presentationSnapshotData == nil)
            #expect(try f.snapshotBytes() == nil)
            #expect(!f.context.hasChanges)
            // An empty queue or a repeated drain cannot erase the first failure.
            await requireDrainFailure(f.presentation, .staleContext)
        }
    }

    @Test
    func pendingForeignEditsAreNeitherFlushedNorRolledBackBySnapshotOrProfile() async throws {
        try await withFixture { f in
            try await f.admit()
            f.foreign.name = "Unrelated pending title"
            let state = try f.state()
            state.set(.string("owned field"), for: "field")
            await requireDrainFailure(f.presentation, .unresolvedWrite)
            f.presentation.select("hanlin.research", conversation: f.record,
                conversationID: f.conversationID, context: f.context, temporary: false)
            await requireDrainFailure(f.presentation, .unresolvedWrite)
            #expect(f.message.presentationSnapshotData == nil && f.record.presentationAssignmentData == nil)
            #expect(try f.snapshotBytes() == nil && f.assignmentBytes() == nil)
            #expect(f.foreign.name == "Unrelated pending title" && f.context.hasChanges)
            #expect(try f.foreignTitle() == "Other conversation")
        }
    }

    @Test(arguments: ChangedRow.allCases)
    func changedOriginalMessageOwnershipIsRejectedBeforeQueuedMutation(_ change: ChangedRow) async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            state.set(.string("retired edit"), for: "field")
            var replacement: ChatMessages?
            switch change {
            case .reparented:
                f.message.record = f.foreign
            case .replacedWithSameID:
                let row = ChatMessages(role: "assistant", text: "Replacement", record: f.record)
                row.id = f.message.id
                f.context.delete(f.message)
                f.context.insert(row)
                replacement = row
            }
            await requireDrainFailure(f.presentation, .staleContext)
            #expect(f.message.presentationSnapshotData == nil)
            #expect(replacement?.presentationSnapshotData == nil)
            #expect(try f.snapshotBytes() == nil)
            #expect(try f.snapshotBytes(for: f.foreignMessage.id) == nil)
            #expect(f.context.hasChanges)
        }
    }

    @Test
    func theSameOriginallyInsertedMessageMayCommitBeforeItsQueuedSnapshot() async throws {
        try await withFixture { f in
            try await f.admit()
            let added = ChatMessages(role: "assistant", text: "Original pending row", record: f.record)
            f.context.insert(added)
            #expect(f.context.insertedModelsArray.contains { $0 === added })
            let state = try f.state(for: added)
            state.set(.string("retained original value"), for: "field")
            let scope = f.authority.capturedScope(for: f.record, in: f.context)
            try scope.perform(on: f.record, in: f.context) { save in try save() }
            #expect(!f.context.insertedModelsArray.contains { $0 === added })
            try await f.presentation.drainSnapshotWrites()
            let bytes = try #require(try f.snapshotBytes(for: added.id))
            let saved = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
            #expect(saved.identity == state.identity && saved.values["field"] == .string("retained original value"))
            #expect(added.record === f.record && !f.context.hasChanges)
        }
    }

    @Test
    func profileSelectionUsesTheOriginalAuthorityAndReportsFailureToDrain() async throws {
        try await withFixture { f in
            try await f.admit()
            f.presentation.select("hanlin.standard", conversation: f.record,
                conversationID: f.conversationID, context: f.context, temporary: false)
            try await f.presentation.drainSnapshotWrites()
            let before = try #require(try f.assignmentBytes())
            let saved = try JSONDecoder().decode(ConversationPresentationAssignment.self, from: before)
            #expect(saved.conversationID == f.conversationID && saved.profile.id == "hanlin.standard")
            #expect(!f.context.hasChanges)
            f.sourceIsCurrent = false
            f.presentation.select("hanlin.research", conversation: f.record,
                conversationID: f.conversationID, context: f.context, temporary: false)
            await requireDrainFailure(f.presentation, .staleContext)
            #expect(f.record.presentationAssignmentData == before && !f.context.hasChanges)
            #expect(try f.assignmentBytes() == before)
        }
    }

    @Test
    func unchangedQueuedSnapshotStillValidatesItsCapturedScope() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            try await f.presentation.drainSnapshotWrites()
            let scope = f.authority.capturedScope(for: f.record, in: f.context)
            try scope.perform(on: f.record, in: f.context) { save in try save() }
            let before = try #require(try f.snapshotBytes())
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            #expect(try encoder.encode(state.snapshot) == before)
            #expect(!f.context.hasChanges)

            // Invoke the original installed queue callback with its unchanged
            // snapshot; do not manufacture a second scheduler or state edit.
            let onChange = try #require(state.onChange)
            onChange(state.snapshot)
            #expect(f.presentation.hasPendingSnapshotWrites)
            f.sourceIsCurrent = false
            await requireDrainFailure(f.presentation, .staleContext)
            #expect(f.message.presentationSnapshotData == before && !f.context.hasChanges)
            #expect(try f.snapshotBytes() == before)
        }
    }

    @Test(arguments: [false, true])
    func managedTemporaryRowsCannotBypassMissingOrExpiredAuthority(_ expires: Bool) async throws {
        try await withFixture { f in
            if expires { try await f.admit() }
            let state = try f.state(temporary: true)
            state.set(.string("temporary managed edit"), for: "field")
            if expires { f.sourceIsCurrent = false }
            f.presentation.select("hanlin.research", conversation: f.record,
                conversationID: f.conversationID, context: f.context, temporary: true)
            await requireDrainFailure(f.presentation, .staleContext)
            #expect(f.message.presentationSnapshotData == nil && f.record.presentationAssignmentData == nil)
            #expect(try f.snapshotBytes() == nil && f.assignmentBytes() == nil)
            #expect(!f.context.hasChanges)
        }
    }

    @Test
    func admittedManagedTemporaryRowsRemainPendingUntilTheOriginalGuardedFlush() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state(temporary: true)
            state.set(.string("temporary managed edit"), for: "field")
            try await f.presentation.drainSnapshotWrites()
            f.presentation.select("hanlin.research", conversation: f.record,
                conversationID: f.conversationID, context: f.context, temporary: true)
            try await f.presentation.drainSnapshotWrites()
            let snapshot = try #require(f.message.presentationSnapshotData)
            let assignment = try #require(f.record.presentationAssignmentData)
            #expect(f.context.hasChanges && !f.presentation.hasPendingSnapshotWrites)
            #expect(try f.snapshotBytes() == nil && f.assignmentBytes() == nil)
            // The temporary flag suppresses this writer's SQL save; it does
            // not grant authority to mutate attached SwiftData objects.
            let scope = f.authority.capturedScope(for: f.record, in: f.context)
            try scope.perform(on: f.record, in: f.context) { save in try save() }
            #expect(try f.snapshotBytes() == snapshot && f.assignmentBytes() == assignment)
            #expect(!f.context.hasChanges)
        }
    }

    @Test
    func originalDetachedTemporaryPresentationStaysInMemory() async throws {
        try await withFixture { f in
            f.authority.invalidate()
            let id = UUID()
            let record = ChatRecords(id: id, name: "Temporary original", type: "chat")
            let message = ChatMessages(role: "assistant", text: "Temporary answer", record: record)
            #expect(record.modelContext == nil && message.modelContext == nil)
            let state = try #require(f.presentation.state(for: message, conversation: record,
                conversationID: id, context: f.context, temporary: true))
            state.set(.string("temporary edit"), for: "field")
            try await f.presentation.drainSnapshotWrites()
            f.presentation.select("hanlin.research", conversation: record,
                conversationID: id, context: f.context, temporary: true)
            try await f.presentation.drainSnapshotWrites()
            #expect(message.presentationSnapshotData != nil && record.presentationAssignmentData != nil)
            #expect(!f.presentation.hasPendingSnapshotWrites && !f.context.hasChanges)
            #expect(record.modelContext == nil && message.modelContext == nil)
            let reader = ModelContext(f.container)
            reader.autosaveEnabled = false
            let messageID = message.id
            #expect(try reader.fetch(FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == messageID })).isEmpty)
            #expect(try f.snapshotBytes() == nil && f.assignmentBytes() == nil)
        }
    }
}
