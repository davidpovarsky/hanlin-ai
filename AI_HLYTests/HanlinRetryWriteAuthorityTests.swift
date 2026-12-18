import Foundation
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinChatUI
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinPresentationKit
import SwiftData
import SwiftUI
import Testing
@testable import AI_Hanlin

/// Exercise the original UI operation with real SwiftData rows and PR29 permits.
/// The fixture never installs a runtime or changes a process-global application.
@MainActor
@Suite("Original UI retry writer", .serialized)
struct HanlinRetryWriteAuthorityTests {
    enum AdmissionFailure: CaseIterable { case empty, expiredSource, replaced, invalidated }

    @MainActor
    private final class Fixture {
        let container: ModelContainer
        let context: ModelContext
        let original: ChatRecords
        let foreign: ChatRecords
        let user: ChatMessages
        let tool: ChatMessages
        let target: ChatMessages
        let laterUser: ChatMessages
        let laterAssistant: ChatMessages
        let foreignMessage: ChatMessages
        let authority: HanlinApplicationLegacyWriteAuthority
        let configuration: HanlinApplicationConfiguration
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let sqlite: HanlinSQLiteConversationStore
        var sourceIsCurrent = true

        init(directory: URL, text: String = "Retry original message") throws {
            let authority = HanlinApplicationLegacyWriteAuthority()
            let configuration = HanlinApplicationConfiguration(appIdentifier: "retry-writer-fixture",
                accountIdentifier: "fixture-account", workspaceIdentifier: "fixture-workspace",
                storage: .inMemory, legacyWriteAuthority: authority)
            let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            context.autosaveEnabled = false
            let original = ChatRecords(id: UUID(), name: "Retry conversation", type: "chat")
            let foreign = ChatRecords(id: UUID(), name: "Other conversation", type: "chat")
            let user = ChatMessages(role: "user", text: text, record: original)
            let tool = ChatMessages(role: "tool", text: "Original tool output", record: original)
            let target = ChatMessages(role: "assistant", text: "Original response", record: original)
            let laterUser = ChatMessages(role: "user", text: "Later question", record: original)
            let laterAssistant = ChatMessages(role: "assistant", text: "Later response", record: original)
            let foreignMessage = ChatMessages(role: "assistant", text: "Other response", record: foreign)
            context.insert(original); context.insert(foreign)
            for row in [user, tool, target, laterUser, laterAssistant, foreignMessage] { context.insert(row) }
            original.messages = [user, tool, target, laterUser, laterAssistant]
            foreign.messages = [foreignMessage]
            try context.save()
            let namespace = try configuration.namespace(conversationID: original.id!, temporary: false)
            let hostContext = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
            let access = try HanlinSharedConversationAccess(verifiedContext: hostContext, isTemporary: false, isPrivate: false)
            self.container = container; self.context = context
            self.original = original; self.foreign = foreign
            self.user = user; self.tool = tool; self.target = target
            self.laterUser = laterUser; self.laterAssistant = laterAssistant; self.foreignMessage = foreignMessage
            self.authority = authority; self.configuration = configuration
            self.hostContext = hostContext; self.access = access
            self.sqlite = try HanlinSQLiteConversationStore(directory: directory, access: access)
        }

        var messages: [ChatMessages] { [user, tool, target, laterUser, laterAssistant] }

        func persistedDraft() throws -> (text: String?, capabilities: Data?, preview: String?) {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = original.id
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            let stored = try #require(rows.count == 1 ? rows.first : nil)
            return withExtendedLifetime(reader) { (stored.input, stored.capabilityDraftData, stored.infoDescription) }
        }

        func admit() async throws {
            _ = try await authority.admitLegacyWrite(for: original.id!, sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: sqlite, access: access) { [weak self] in
                    guard let self, sourceIsCurrent else { throw HanlinHostError.staleContext }
                }
        }

        func persistedIDs(_ record: ChatRecords) throws -> Set<UUID> {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = record.id
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            #expect(rows.count == 1)
            let stored = try #require(rows.first)
            return withExtendedLifetime(reader) { Set((stored.messages ?? []).map(\.id)) }
        }

        func persistedForeignTitle() throws -> String? {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = foreign.id
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            let stored = try #require(rows.first)
            return withExtendedLifetime(reader) { stored.name }
        }
    }

    private func withFixture(text: String = "Retry original message",
                             _ operation: (Fixture) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinRetryWriter-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = try Fixture(directory: directory, text: text)
        defer { fixture.authority.invalidate() }
        try await operation(fixture)
    }

    @Test(arguments: ["Retry with original English", "ניסיון חוזר עם ההודעה המקורית"])
    func cleanupIsDurableBeforeTheNextTurnAndHasNoQueuedDeletion(_ text: String) async throws {
        try await withFixture(text: text) { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            var visible = f.messages
            #expect(try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: f.target,
                chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope))
            #expect(visible.count == 1 && visible.first === f.user && visible.first?.text == text)
            #expect(try f.persistedIDs(f.original) == [f.user.id])
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(!f.context.hasChanges)

            let next = ChatMessages(role: "assistant", text: "New response after retry", record: f.original)
            try scope.perform(on: f.original, in: f.context) { save in
                f.context.insert(next)
                try save()
            }
            await Task.yield()
            #expect(try f.persistedIDs(f.original) == [f.user.id, next.id])
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func aCapturedClosedWriterCannotPublishRemoval(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            var visible = f.messages
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: f.target,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                Issue.record("Retry accepted a closed original writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(visible.map(\.id) == before && visible.allSatisfy { !$0.isDeleted })
            #expect(try f.persistedIDs(f.original) == Set(before))
            #expect(f.context.deletedModelsArray.isEmpty && !f.context.hasChanges)
        }
    }

    @Test
    func foreignPendingEditsAreNeitherSavedNorRolledBackByRetry() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            f.foreign.name = "Unsaved other title"
            var visible = f.messages
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: f.target,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                Issue.record("Retry accepted unrelated pending writes")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            #expect(visible.map(\.id) == before && f.foreign.name == "Unsaved other title")
            #expect(f.context.hasChanges && f.context.deletedModelsArray.isEmpty)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(try f.persistedIDs(f.original) == Set(before))
        }
    }

    @Test(arguments: [false, true])
    func aForeignOrReparentedMessageCannotJoinTheDeletedTail(_ reparented: Bool) async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            if reparented { f.foreignMessage.record = f.original }
            var visible = f.messages + [f.foreignMessage]
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: f.target,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                Issue.record("Retry accepted a foreign message")
            } catch {
                #expect(error as? HanlinHostError == (reparented ? .unresolvedWrite : .staleContext))
            }
            #expect(visible.map(\.id) == before && f.context.deletedModelsArray.isEmpty)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(f.foreignMessage.record === (reparented ? f.original : f.foreign))
        }
    }

    @Test
    func detachedDisplayRowsLeaveWithTheirOriginalPersistedTurn() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let display = ChatMessages(role: "error", text: "Display-only original failure")
            var visible = f.messages + [display]
            #expect(try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: f.target,
                chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope))
            #expect(visible.count == 1 && visible.first === f.user)
            #expect(try f.persistedIDs(f.original) == [f.user.id])
            #expect(display.modelContext == nil && !display.isDeleted && !f.context.hasChanges)
        }
    }

    @Test
    func anEphemeralRetryNeverTouchesThePersistentContext() async throws {
        try await withFixture { (f: Fixture) async throws -> Void in
            let temporary = ChatRecords(id: UUID(), name: "Temporary", type: "chat")
            let user = ChatMessages(role: "user", text: "Temporary request", record: temporary)
            let answer = ChatMessages(role: "assistant", text: "Temporary answer", record: temporary)
            temporary.messages = [user, answer]
            var visible = [user, answer]
            let scope = HanlinApplicationLegacyWriteAuthority.capture(for: temporary, in: f.context)
            #expect(try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: answer,
                chatTemps: &visible, record: temporary, context: f.context, temporary: true, scope: scope))
            #expect(visible.count == 1 && visible.first === user)
            #expect((temporary.messages ?? []).map(\.id) == [user.id])
            #expect(temporary.modelContext == nil && !f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    enum QuoteRemoval: CaseIterable { case single, retry, history }

    @Test(arguments: QuoteRemoval.allCases)
    func quoteRemovalRollsBackAtSaveAndCommitsWithItsSource(_ operation: QuoteRemoval) async throws {
        try await withFixture { f in
            let id = try #require(f.original.id)
            let removed = try #require(HanlinMessageQuote(conversationID: id, messageID: f.target.id,
                text: "Original response"))
            let kept = try #require(HanlinMessageQuote(conversationID: id, messageID: f.user.id,
                text: "Retry original message"))
            let capability = HanlinCapabilityAttachment(
                reference: .init(kind: .tool, sourceID: "draft-fixture", capabilityID: "review", revision: "1"),
                title: "Original selected capability", actionID: "inspect",
                configuration: .object([:]), presentationIconKey: "magnifyingglass")
            let before = try HanlinDraftPersistence.capabilityData(for: [capability], quotes: [removed, kept])
            let after = try HanlinDraftPersistence.capabilityData(for: [capability],
                quotes: operation == .history ? [] : [kept])
            f.original.input = "Unsent"
            f.original.capabilityDraftData = before
            try f.context.save()
            let ids = f.messages.map(\.id)
            var visible = f.messages
            var reject = true
            var reachedSave = false
            _ = try await f.authority.admitLegacyWrite(for: id, sceneID: f.hostContext.sceneID,
                configuration: f.configuration, modelContext: f.context, store: f.sqlite, access: f.access) {
                    [weak f] in
                    guard let f else { throw HanlinHostError.staleContext }
                    if reject && f.original.capabilityDraftData == after &&
                        f.context.deletedModelsArray.contains(where: { $0 === f.target }) {
                        reachedSave = true
                        throw HanlinHostError.unresolvedWrite
                    }
                }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let store = HanlinAppConversationStore(context: f.context, conversation: f.original,
                namespace: f.hostContext.namespace, conversationID: id, temporary: false,
                legacyWriteAuthority: f.authority)
            @MainActor func remove() throws -> [UUID] {
                switch operation {
                case .single:
                    _ = try ChatTurnStateOperations.deleteMessages(targetMessage: f.target,
                        originalGroup: [f.target], chatTemps: &visible, record: f.original,
                        context: f.context, temporary: false, scope: scope)
                    return ids.filter { $0 != removed.messageID }
                case .retry:
                    _ = try ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: f.target,
                        chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                    return [kept.messageID]
                case .history:
                    return [try store.clearHistory(replacementText: "Cleared").id]
                }
            }
            f.original.name = "Pending title"
            do {
                _ = try remove()
                Issue.record("Unexpected successful save")
                return
            } catch HanlinHostError.unresolvedWrite {}
            #expect(reachedSave)
            #expect(!f.context.hasChanges)
            #expect(f.original.name == "Pending title")
            #expect(f.original.capabilityDraftData == before)
            #expect(visible.map(\.id) == ids)
            #expect(Set((f.original.messages ?? []).map(\.id)) == Set(ids))
            #expect(try f.persistedIDs(f.original) == Set(ids))
            #expect(try f.persistedDraft().capabilities == before)
            reject = false
            let expected = try remove()
            if operation != .history { #expect(visible.map(\.id) == expected) }
            #expect(try f.persistedIDs(f.original) == Set(expected))
            #expect(try f.persistedDraft().capabilities == after)
            #expect(try f.persistedDraft().text == "Unsent")
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    @Test(arguments: [false, true])
    func deletionPersistsOnlyTheCapturedSingleMessageOrAssistantGroup(_ group: Bool) async throws {
        try await withFixture { f in
            f.tool.role = "assistant"
            f.tool.groupID = f.target.groupID
            try f.context.save()
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            var visible = f.messages
            let targets = group ? [f.tool, f.target] : [f.target]
            #expect(try ChatTurnStateOperations.deleteMessages(targetMessage: f.target,
                originalGroup: targets, chatTemps: &visible, record: f.original,
                context: f.context, temporary: false, scope: scope))
            let expected = group
                ? [f.user.id, f.laterUser.id, f.laterAssistant.id]
                : [f.user.id, f.tool.id, f.laterUser.id, f.laterAssistant.id]
            #expect(visible.map(\.id) == expected)
            #expect(try f.persistedIDs(f.original) == Set(expected))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func deletionRejectsTheCapturedClosedWriterBeforeChangingAnyRow(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            var visible = f.messages
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.deleteMessages(targetMessage: f.target,
                    originalGroup: [f.target], chatTemps: &visible, record: f.original,
                    context: f.context, temporary: false, scope: scope)
                Issue.record("Deletion accepted a closed original writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(visible.map(\.id) == before && visible.allSatisfy { !$0.isDeleted })
            #expect(try f.persistedIDs(f.original) == Set(before))
            #expect(f.context.deletedModelsArray.isEmpty && !f.context.hasChanges)
        }
    }

    @Test
    func deletionDoesNotSaveOrRollBackAnotherConversationsPendingEdit() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            f.foreign.name = "Unsaved unrelated title"
            var visible = f.messages
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.deleteMessages(targetMessage: f.target,
                    originalGroup: [f.target], chatTemps: &visible, record: f.original,
                    context: f.context, temporary: false, scope: scope)
                Issue.record("Deletion accepted unrelated pending writes")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            #expect(visible.map(\.id) == before && f.context.deletedModelsArray.isEmpty)
            #expect(f.foreign.name == "Unsaved unrelated title" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(try f.persistedIDs(f.original) == Set(before))
        }
    }

    enum DeleteSourceFailure: CaseIterable { case foreign, reparented, replacedObject }

    @Test(arguments: DeleteSourceFailure.allCases)
    func deletionRejectsForeignReparentedAndReplacedObjects(_ failure: DeleteSourceFailure) async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            var visible = f.messages
            let target: ChatMessages
            switch failure {
            case .foreign:
                target = f.foreignMessage
                visible.append(target)
            case .reparented:
                target = f.foreignMessage
                target.record = f.original
                visible.append(target)
            case .replacedObject:
                target = ChatMessages(role: "assistant", text: "Obsolete display object")
                target.id = f.target.id
            }
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.deleteMessages(targetMessage: target,
                    originalGroup: [target], chatTemps: &visible, record: f.original,
                    context: f.context, temporary: false, scope: scope)
                Issue.record("Deletion accepted a different original row")
            } catch {
                #expect(error as? HanlinHostError == (failure == .reparented ? .unresolvedWrite : .staleContext))
            }
            #expect(visible.map(\.id) == before && f.context.deletedModelsArray.isEmpty)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(f.foreignMessage.record === (failure == .reparented ? f.original : f.foreign))
        }
    }

    @Test(arguments: [false, true])
    func deletionKeepsDetachedDisplayAndEphemeralRowsOutOfThePersistentStore(_ ephemeral: Bool) async throws {
        try await withFixture { f in
            if ephemeral {
                let temporary = ChatRecords(id: UUID(), name: "Temporary", type: "chat")
                let user = ChatMessages(role: "user", text: "Temporary request", record: temporary)
                let answer = ChatMessages(role: "assistant", text: "Temporary answer", record: temporary)
                temporary.messages = [user, answer]
                var visible = [user, answer]
                let scope = HanlinApplicationLegacyWriteAuthority.capture(for: temporary, in: f.context)
                #expect(try ChatTurnStateOperations.deleteMessages(targetMessage: answer,
                    originalGroup: [answer], chatTemps: &visible, record: temporary,
                    context: f.context, temporary: true, scope: scope))
                #expect(visible.count == 1 && visible.first === user)
                #expect((temporary.messages ?? []).map(\.id) == [user.id])
                #expect(temporary.modelContext == nil)
            } else {
                try await f.admit()
                let scope = f.authority.capturedScope(for: f.original, in: f.context)
                let display = ChatMessages(role: "error", text: "Original detached failure")
                var visible = f.messages + [display]
                #expect(try ChatTurnStateOperations.deleteMessages(targetMessage: display,
                    originalGroup: [display], chatTemps: &visible, record: f.original,
                    context: f.context, temporary: false, scope: scope))
                #expect(visible.map(\.id) == f.messages.map(\.id))
                #expect(display.modelContext == nil && !display.isDeleted)
            }
            #expect(!f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    @Test
    func originalDraftPreservesRawUnicodeAndCapabilityEditsWithoutRepeatedSaves() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let composed = "\u{05d8}\u{05d9}\u{05d5}\u{05d8}\u{05d4} caf\u{00e9}"
            let decomposed = "\u{05d8}\u{05d9}\u{05d5}\u{05d8}\u{05d4} cafe\u{0301}"
            #expect(composed == decomposed && !composed.utf8.elementsEqual(decomposed.utf8))
            let capability = HanlinCapabilityAttachment(
                reference: .init(kind: .tool, sourceID: "draft-fixture", capabilityID: "review", revision: "1"),
                title: "Original selected capability", actionID: "inspect",
                configuration: .object(["prompt": .string("Original value")]),
                presentationIconKey: "magnifyingglass")
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: composed, attachments: [capability],
                record: f.original, in: f.context, scope: scope))
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: decomposed, attachments: [capability],
                record: f.original, in: f.context, scope: scope))
            let first = try f.persistedDraft()
            #expect(first.text?.utf8.elementsEqual(decomposed.utf8) == true)
            let encoded = try #require(first.capabilities)
            #expect(try JSONDecoder().decode([HanlinCapabilityAttachment].self, from: encoded) == [capability])
            #expect(try !HanlinDraftPersistence.persistOriginalDraft(text: decomposed, attachments: [capability],
                record: f.original, in: f.context, scope: scope))
            #expect(!f.context.hasChanges)

            var edited = capability
            edited.setValue(.string("Edited value"), forKey: "prompt")
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: decomposed, attachments: [edited],
                record: f.original, in: f.context, scope: scope))
            let editedData = try #require(try f.persistedDraft().capabilities)
            #expect(try JSONDecoder().decode([HanlinCapabilityAttachment].self, from: editedData) == [edited])
            #expect(capability.value(forKey: "prompt") == .string("Original value"))
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: decomposed, attachments: [],
                record: f.original, in: f.context, scope: scope))
            #expect(try f.persistedDraft().capabilities == nil)
            #expect(try !HanlinDraftPersistence.persistOriginalDraft(text: decomposed, attachments: [],
                record: f.original, in: f.context, scope: scope))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func aDraftCapturedBeforeSuspensionCannotAcquireAReplacementWriter(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let before = try f.persistedDraft()
            await Task.yield()
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            do {
                _ = try HanlinDraftPersistence.persistOriginalDraft(text: "Late captured draft", attachments: [],
                    record: f.original, in: f.context, scope: scope)
                Issue.record("An expired draft acquired a current writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            let after = try f.persistedDraft()
            #expect(after.text == before.text && after.capabilities == before.capabilities)
            #expect(f.original.input == before.text && f.original.capabilityDraftData == before.capabilities)
            #expect(!f.context.hasChanges)
        }
    }

    @Test
    func aDraftCannotFlushOrRollBackAnUnrelatedPendingEdit() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let before = try f.persistedDraft()
            f.foreign.name = "Unrelated pending edit"
            do {
                _ = try HanlinDraftPersistence.persistOriginalDraft(text: "Current draft", attachments: [],
                    record: f.original, in: f.context, scope: scope)
                Issue.record("Draft save flushed another conversation")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            let after = try f.persistedDraft()
            #expect(after.text == before.text && after.capabilities == before.capabilities)
            #expect(f.original.input == before.text && f.original.capabilityDraftData == before.capabilities)
            #expect(f.foreign.name == "Unrelated pending edit" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
        }
    }

    @Test
    func aDetachedDraftCannotBeSavedIntoThePersistentContext() async throws {
        try await withFixture { (f: Fixture) async throws -> Void in
            let temporary = ChatRecords(id: UUID(), name: "Temporary draft", type: "chat")
            temporary.input = "Keep this local text"
            let scope = HanlinApplicationLegacyWriteAuthority.capture(for: temporary, in: f.context)
            do {
                _ = try HanlinDraftPersistence.persistOriginalDraft(text: "Incorrect persistent draft", attachments: [],
                    record: temporary, in: f.context, scope: scope)
                Issue.record("A detached draft entered the persistent writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(temporary.input == "Keep this local text" && temporary.modelContext == nil)
            #expect(!f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }
    @Test
    func historyDeparturePersistsDraftCapabilitiesAndPreviewTogether() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let attachment = HanlinCapabilityAttachment(
                reference: .init(kind: .tool, sourceID: "departure-fixture", capabilityID: "inspect", revision: "1"),
                title: "Selected original tool", actionID: "inspect",
                configuration: .object(["query": .string("Latest unsent value")]),
                presentationIconKey: "magnifyingglass")
            let text = "\u{05d8}\u{05d9}\u{05d5}\u{05d8}\u{05d4} before leaving"
            let preview = "[Draft] " + text
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: text, attachments: [attachment],
                record: f.original, in: f.context, scope: scope, preview: preview))
            let saved = try f.persistedDraft()
            #expect(saved.text?.utf8.elementsEqual(text.utf8) == true && saved.preview == preview)
            let data = try #require(saved.capabilities)
            #expect(try JSONDecoder().decode([HanlinCapabilityAttachment].self, from: data) == [attachment])
            #expect(try !HanlinDraftPersistence.persistOriginalDraft(text: text, attachments: [attachment],
                record: f.original, in: f.context, scope: scope, preview: preview))

            let composedPreview = "caf\u{00e9}"
            let decomposedPreview = "cafe\u{0301}"
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: text, attachments: [attachment],
                record: f.original, in: f.context, scope: scope, preview: composedPreview))
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: text, attachments: [attachment],
                record: f.original, in: f.context, scope: scope, preview: decomposedPreview))
            #expect(try f.persistedDraft().preview?.utf8.elementsEqual(decomposedPreview.utf8) == true)
            #expect(!f.context.hasChanges && f.original.input == text)
        }
    }

    @Test
    func matchingPendingDraftValuesStillRequireAnActualGuardedSave() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let text = "Matching but not yet committed"
            let preview = "[Draft] " + text
            f.original.input = text
            f.original.infoDescription = preview
            #expect(f.context.hasChanges)
            #expect(try f.persistedDraft().text != text)
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: text, attachments: [],
                record: f.original, in: f.context, scope: scope, preview: preview))
            let saved = try f.persistedDraft()
            #expect(saved.text == text && saved.preview == preview && saved.capabilities == nil)
            #expect(!f.context.hasChanges)
            #expect(try !HanlinDraftPersistence.persistOriginalDraft(text: text, attachments: [],
                record: f.original, in: f.context, scope: scope, preview: preview))
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func departurePreviewCannotAcquireAReplacementWriter(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let before = try f.persistedDraft()
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            do {
                _ = try HanlinDraftPersistence.persistOriginalDraft(text: "Unaccepted departure", attachments: [],
                    record: f.original, in: f.context, scope: scope, preview: "Unaccepted preview")
                Issue.record("Departure persisted through a retired writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            let after = try f.persistedDraft()
            #expect(after.text == before.text && after.capabilities == before.capabilities && after.preview == before.preview)
            #expect(f.original.input == before.text && f.original.infoDescription == before.preview)
            #expect(!f.context.hasChanges)
        }
    }

    @Test
    func ephemeralDeparturePreservesItsDraftWithoutFlushingPersistentEdits() async throws {
        try await withFixture { (f: Fixture) async throws -> Void in
            let temporary = ChatRecords(id: UUID(), name: "Temporary departure", type: "chat")
            f.foreign.name = "Keep unrelated pending title"
            let scope = HanlinApplicationLegacyWriteAuthority.capture(for: temporary, in: f.context)
            #expect(try HanlinDraftPersistence.persistOriginalDraft(text: "Ephemeral unsent text", attachments: [],
                record: temporary, in: f.context, scope: scope, temporary: true, preview: "[Draft] Ephemeral unsent text"))
            #expect(temporary.modelContext == nil && temporary.input == "Ephemeral unsent text")
            #expect(temporary.infoDescription == "[Draft] Ephemeral unsent text")
            #expect(f.foreign.name == "Keep unrelated pending title" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }

    @Test(arguments: ["Imported English answer", "\u{05ea}\u{05e9}\u{05d5}\u{05d1}\u{05d4} \u{05de}\u{05d9}\u{05d5}\u{05d1}\u{05d0}\u{05ea} cafe\u{0301}"])
    func importedRowsAndPreviewAreDurableBeforeVisiblePublication(_ text: String) async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let first = ChatMessages(role: "user", text: "Imported question", record: nil)
            let last = ChatMessages(role: "assistant", text: String(repeating: text, count: 8), record: nil)
            var visible = f.messages
            let before = visible.map(\.id)
            #expect(try ChatTurnStateOperations.appendImportedMessages([first, last],
                chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope))
            #expect(visible.map(\.id) == before + [first.id, last.id])
            #expect(visible.suffix(2).first === first && visible.last === last)
            #expect(first.record === f.original && last.record === f.original)
            #expect(first.modelContext === f.context && last.modelContext === f.context)
            #expect(try f.persistedIDs(f.original) == Set(before + [first.id, last.id]))
            #expect(try f.persistedDraft().preview?.utf8.elementsEqual(String(last.text!.prefix(90)).utf8) == true)
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func aClosedImportWriterCannotAttachOrPublishRows(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            let imported = ChatMessages(role: "assistant", text: "Do not import", record: nil)
            var visible = f.messages
            let before = visible.map(\.id)
            let beforePreview = try f.persistedDraft().preview
            do {
                _ = try ChatTurnStateOperations.appendImportedMessages([imported],
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                Issue.record("Import used a closed original writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(visible.map(\.id) == before && imported.record == nil && imported.modelContext == nil)
            #expect(try f.persistedIDs(f.original) == Set(before))
            #expect(try f.persistedDraft().preview == beforePreview)
            #expect(!f.context.hasChanges)
        }
    }

    @Test
    func importCannotFlushOrRollBackAnotherConversation() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let imported = ChatMessages(role: "assistant", text: "Not yet accepted", record: nil)
            var visible = f.messages
            let before = visible.map(\.id)
            f.foreign.name = "Keep this unrelated pending edit"
            do {
                _ = try ChatTurnStateOperations.appendImportedMessages([imported],
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                Issue.record("Import flushed a foreign pending edit")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            #expect(visible.map(\.id) == before && imported.record == nil && imported.modelContext == nil)
            #expect(try f.persistedIDs(f.original) == Set(before))
            #expect(f.foreign.name == "Keep this unrelated pending edit" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
        }
    }

    @Test(arguments: [0, 1, 2])
    func importRejectsDuplicateOrAlreadyAttachedObjects(_ variant: Int) async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let imported = ChatMessages(role: "assistant", text: "Fresh original import", record: nil)
            let rows: [ChatMessages]
            switch variant {
            case 0: rows = [imported, imported]
            case 1: imported.id = f.target.id; rows = [imported]
            default: rows = [f.foreignMessage]
            }
            var visible = f.messages
            let before = visible.map(\.id)
            do {
                _ = try ChatTurnStateOperations.appendImportedMessages(rows,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false, scope: scope)
                Issue.record("Import accepted a duplicate or borrowed row")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(visible.map(\.id) == before && imported.record == nil && imported.modelContext == nil)
            #expect(f.foreignMessage.record === f.foreign && !f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(before))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    @Test
    func detachedTemporaryImportStaysLocalAndPreservesForeignPendingEdits() async throws {
        try await withFixture { (f: Fixture) async throws -> Void in
            let record = ChatRecords(id: UUID(), name: "Temporary imported conversation", type: "chat")
            let old = ChatMessages(role: "user", text: "Existing local question", record: record)
            record.messages = [old]
            let imported = ChatMessages(role: "assistant", text: "Local imported answer", record: nil)
            var visible = [old]
            let scope = HanlinApplicationLegacyWriteAuthority.capture(for: record, in: f.context)
            f.foreign.name = "Keep pending foreign title"
            #expect(try ChatTurnStateOperations.appendImportedMessages([imported],
                chatTemps: &visible, record: record, context: f.context, temporary: true, scope: scope))
            #expect(visible.count == 2 && visible.last === imported)
            #expect(record.messages?.count == 2 && imported.record === record)
            #expect(record.modelContext == nil && imported.modelContext == nil)
            #expect(record.infoDescription == imported.text && record.lastEdited == imported.timestamp)
            #expect(f.foreign.name == "Keep pending foreign title" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }


    @Test(arguments: AdmissionFailure.allCases)
    func aPickerCompletionKeepsTheScopeCapturedBeforePresentation(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let request = ChatTurnStateOperations.ImportRequest(record: f.original, context: f.context,
                temporary: false, sceneID: f.hostContext.sceneID, suppliedSceneID: f.hostContext.sceneID,
                scope: f.authority.capturedScope(for: f.original, in: f.context))
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            do {
                try request.requireCurrent(activeID: request.id, currentOrigin: request.origin, sceneAdmitted: true)
                Issue.record("Late picker completion refreshed its original scope")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(!f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }

    @Test(arguments: ["same-ID row", "context", "temporary", "scene", "supplied scene", "replacement request", "retired scene", "router replacement", "route withdrawn", "route changed", "route changed before observer"])
    func anImportRequestRequiresItsExactCurrentOrigin(_ change: String) async throws {
        try await withFixture { f in
            try await f.admit()
            let originalRoute = HanlinActiveComposerSessionBridge()
            originalRoute.expectedActiveSessionID = f.original.id
            let request = ChatTurnStateOperations.ImportRequest(record: f.original, context: f.context,
                temporary: false, sceneID: f.hostContext.sceneID, suppliedSceneID: f.hostContext.sceneID, route: originalRoute,
                scope: f.authority.capturedScope(for: f.original, in: f.context))
            try request.requireCurrent(activeID: request.id, currentOrigin: request.origin, sceneAdmitted: true, expectedActiveSessionID: f.original.id)
            var record = f.original
            var context = f.context
            var temporary = false
            var sceneID = f.hostContext.sceneID
            var suppliedSceneID: UUID? = f.hostContext.sceneID
            var activeID: UUID? = request.id
            var admitted = true
            var route = originalRoute
            var expectedActiveSessionID = f.original.id
            var replacement: ChatTurnStateOperations.ImportRequest?
            switch change {
            case "same-ID row": record = ChatRecords(id: f.original.id!, name: "Replacement object", type: "chat")
            case "context": context = ModelContext(f.container); context.autosaveEnabled = false
            case "temporary": temporary = true
            case "scene": sceneID = UUID()
            case "supplied scene": suppliedSceneID = UUID()
            case "replacement request":
                let next = ChatTurnStateOperations.ImportRequest(record: f.original, context: f.context,
                    temporary: false, sceneID: f.hostContext.sceneID, suppliedSceneID: f.hostContext.sceneID, route: originalRoute,
                    scope: f.authority.capturedScope(for: f.original, in: f.context))
                replacement = next; activeID = next.id
            case "router replacement": route = HanlinActiveComposerSessionBridge()
            case "route withdrawn": expectedActiveSessionID = nil
            case "route changed": expectedActiveSessionID = UUID(); originalRoute.expectedActiveSessionID = expectedActiveSessionID
            case "route changed before observer": originalRoute.expectedActiveSessionID = UUID()
            default: admitted = false
            }
            let origin = ChatTurnStateOperations.ImportOrigin(record: record, context: context,
                temporary: temporary, sceneID: sceneID, suppliedSceneID: suppliedSceneID, route: route)
            #expect(!request.isCurrent(activeID: activeID, currentOrigin: origin, sceneAdmitted: admitted, expectedActiveSessionID: expectedActiveSessionID))
            do {
                try request.requireCurrent(activeID: activeID, currentOrigin: origin, sceneAdmitted: admitted, expectedActiveSessionID: expectedActiveSessionID)
                Issue.record("Late import borrowed a different UI origin")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            if let replacement {
                try replacement.requireCurrent(activeID: activeID, currentOrigin: replacement.origin, sceneAdmitted: true, expectedActiveSessionID: expectedActiveSessionID)
            }
            #expect(!f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }



    private func seedInlineActivity(_ f: Fixture) throws -> AgentRun {
        let run = AgentRun(groupID: f.target.groupID, providerID: "fixture-provider", modelID: "original-model")
        f.target.agentRun = run
        try f.context.save()
        return run
    }

    private func persistedInlineActivity(_ rowID: UUID, in container: ModelContainer) throws -> AgentRun {
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        let rows = try reader.fetch(FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == rowID }))
        let row = try #require(rows.count == 1 ? rows.first : nil)
        return try #require(row.agentRun)
    }

    @Test
    func inlineActivityEventsCommitThroughTheCapturedOriginalWriter() async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            var next = original
            next.modelID = "same-original-stream"
            try ChatTurnStateOperations.updateInlineAgentRun(next, originalRunID: original.id,
                source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                context: f.context, temporary: false, scope: scope, commit: false)
            #expect(f.target.agentRun?.modelID == next.modelID && f.context.hasChanges)
            #expect(try persistedInlineActivity(f.target.id, in: f.container).modelID == original.modelID)
            next.status = .completed
            next.completedAt = Date(timeIntervalSince1970: 1_796_000_000)
            try ChatTurnStateOperations.updateInlineAgentRun(next, originalRunID: original.id,
                source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                context: f.context, temporary: false, scope: scope, commit: true)
            let stored = try persistedInlineActivity(f.target.id, in: f.container)
            #expect(stored.id == original.id && stored.status == .completed)
            #expect(stored.modelID == next.modelID && stored.completedAt == next.completedAt)
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func inlineActivityClosedCaptureCannotValidateMutateOrSave(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            var completed = original; completed.status = .completed
            for run in [nil, completed] as [AgentRun?] {
                do {
                    try ChatTurnStateOperations.updateInlineAgentRun(run, originalRunID: original.id,
                        source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                        context: f.context, temporary: false, scope: scope, commit: run != nil)
                    Issue.record("Inline activity accepted a closed captured writer")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
            }
            #expect(f.target.agentRun == original && !f.context.hasChanges)
            #expect(try persistedInlineActivity(f.target.id, in: f.container).status == .running)
        }
    }

    @Test
    func inlineActivityDoesNotFlushOrRollBackForeignPendingEdits() async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            f.foreign.name = "Uncommitted foreign title"
            var completed = original; completed.status = .completed
            do {
                try ChatTurnStateOperations.updateInlineAgentRun(completed, originalRunID: original.id,
                    source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                    context: f.context, temporary: false, scope: scope, commit: true)
                Issue.record("Inline activity flushed another conversation")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            #expect(f.target.agentRun == original)
            #expect(f.foreign.name == "Uncommitted foreign title" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(try persistedInlineActivity(f.target.id, in: f.container).status == .running)
        }
    }

    @Test(arguments: [false, true])
    func inlineActivityRejectsForeignAndReparentedActivityRows(_ reparented: Bool) async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            f.foreignMessage.groupID = f.target.groupID
            f.foreignMessage.agentRun = original
            try f.context.save()
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            if reparented { f.foreignMessage.record = f.original }
            var completed = original; completed.status = .completed
            do {
                try ChatTurnStateOperations.updateInlineAgentRun(completed, originalRunID: original.id,
                    source: f.target, activity: f.foreignMessage, chatTemps: f.messages + [f.foreignMessage],
                    record: f.original, context: f.context, temporary: false, scope: scope, commit: true)
                Issue.record("Inline activity borrowed another conversation's row")
            } catch {
                #expect(error as? HanlinHostError == (reparented ? .unresolvedWrite : .staleContext))
            }
            #expect(f.foreignMessage.agentRun == original)
            #expect(try persistedInlineActivity(f.foreignMessage.id, in: f.container).status == .running)
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    @Test(arguments: ["changedRun", "publishedRun", "replacement", "duplicate", "group"])
    func inlineActivityRejectsChangedRunsAndVisibleIncarnations(_ change: String) async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            var visible = f.messages
            var next = original; next.status = .completed
            switch change {
            case "changedRun":
                f.target.agentRun = AgentRun(groupID: f.target.groupID)
            case "publishedRun":
                next.id = UUID()
            case "replacement":
                let replacement = ChatMessages(role: "assistant", text: "replacement")
                replacement.id = f.target.id
                visible = visible.map { $0 === f.target ? replacement : $0 }
            case "duplicate":
                visible.append(f.target)
            default:
                next.groupID = UUID()
            }
            let pendingBefore = f.target.agentRun
            do {
                try ChatTurnStateOperations.updateInlineAgentRun(next, originalRunID: original.id,
                    source: f.target, activity: f.target, chatTemps: visible, record: f.original,
                    context: f.context, temporary: false, scope: scope, commit: true)
                Issue.record("Inline activity accepted a changed row or run")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(f.target.agentRun == pendingBefore)
            #expect(try persistedInlineActivity(f.target.id, in: f.container).id == original.id)
            #expect(try persistedInlineActivity(f.target.id, in: f.container).status == .running)
        }
    }

    @Test
    func inlineActivityDetachedTemporaryRowsNeverSaveTheContext() async throws {
        try await withFixture { f in
            f.foreign.name = "Unsaved foreign draft"
            let temporary = ChatRecords(id: UUID(), name: "Temporary", type: "chat")
            let row = ChatMessages(role: "assistant", text: "Temporary output", record: temporary)
            let original = AgentRun(groupID: row.groupID)
            row.agentRun = original
            temporary.messages = [row]
            var next = original; next.status = .completed
            let closedScope = f.authority.capturedScope(for: f.original, in: f.context)
            try ChatTurnStateOperations.updateInlineAgentRun(next, originalRunID: original.id,
                source: row, activity: row, chatTemps: [row], record: temporary, context: f.context,
                temporary: true, scope: closedScope, commit: true)
            #expect(row.agentRun?.status == .completed && row.modelContext == nil && temporary.modelContext == nil)
            #expect(f.foreign.name == "Unsaved foreign draft" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
        }
    }

    @Test(arguments: [AdmissionFailure.expiredSource, .replaced, .invalidated])
    func inlineActivityLateCompletionCannotRefreshItsCapturedPermit(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            var event = original; event.modelID = "pending-original-event"
            try ChatTurnStateOperations.updateInlineAgentRun(event, originalRunID: original.id,
                source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                context: f.context, temporary: false, scope: scope, commit: false)
            switch failure {
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            case .empty: Issue.record("Unexpected fixture case")
            }
            var completed = event; completed.status = .completed
            do {
                try ChatTurnStateOperations.updateInlineAgentRun(completed, originalRunID: original.id,
                    source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                    context: f.context, temporary: false, scope: scope, commit: true)
                Issue.record("Late inline completion borrowed a newer permit")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(f.target.agentRun?.status == .running && f.target.agentRun?.modelID == event.modelID)
            #expect(f.context.hasChanges)
            let stored = try persistedInlineActivity(f.target.id, in: f.container)
            #expect(stored.status == .running && stored.modelID == original.modelID)
        }
    }

    @Test(arguments: ["admitted", "empty", "expiredSource", "replaced", "invalidated"])
    func inlineActivityAttachedTemporaryRowsValidateWithoutDurableSave(_ admission: String) async throws {
        try await withFixture { f in
            let original = try seedInlineActivity(f)
            if admission != "empty" { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch admission {
            case "expiredSource": f.sourceIsCurrent = false
            case "replaced": try await f.admit()
            case "invalidated": f.authority.invalidate()
            default: break
            }
            var completed = original; completed.status = .completed
            do {
                try ChatTurnStateOperations.updateInlineAgentRun(completed, originalRunID: original.id,
                    source: f.target, activity: f.target, chatTemps: f.messages, record: f.original,
                    context: f.context, temporary: true, scope: scope, commit: true)
                #expect(admission == "admitted")
            } catch {
                #expect(admission != "admitted" && error as? HanlinHostError == .staleContext)
            }
            #expect(f.original.modelContext === f.context && f.target.modelContext === f.context)
            #expect(f.target.agentRun?.status == (admission == "admitted" ? .completed : .running))
            #expect(f.context.hasChanges == (admission == "admitted"))
            let stored = try persistedInlineActivity(f.target.id, in: f.container)
            #expect(stored.id == original.id && stored.status == .running)
        }
    }


    @Test(arguments: [false, true])
    func sendPreparationUsesTheOriginalBatchedSaveBoundary(_ includeUser: Bool) async throws {
        try await withFixture { f in
            let draft = Data("original-capability-draft".utf8)
            f.original.capabilityDraftData = draft
            try f.context.save()
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let user = includeUser ? ChatMessages(role: "user", text: "שליחה מקורית — original send") : nil
            let assistant = ChatMessages(role: "assistant", text: "", reasoning: "")
            let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "original")
            assistant.agentRun = coordinator.run
            var visible = f.messages
            try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                clearCapabilityDraft: includeUser, scope: scope)
            let expected = Set(f.messages.map(\.id) + [user].compactMap { $0?.id } + [assistant.id])
            #expect(visible.last === assistant && Set(visible.map(\.id)) == expected)
            #expect(assistant.record === f.original && assistant.modelContext === f.context)
            #expect(user == nil || (user?.record === f.original && user?.modelContext === f.context))
            #expect(f.original.capabilityDraftData == (includeUser ? nil : draft))
            // The original projection, not the preparation path, saves the batch.
            #expect(f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedDraft().capabilities == draft)
            let projection = HanlinConversationStreamProjection(record: f.original, context: f.context,
                messages: visible, assistant: assistant, coordinator: coordinator, legacyWriteScope: scope)
            projection.consume(StreamData(content: "Original persisted answer"))
            try projection.finish()
            #expect(projection.completionStatus == "completed" && !f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == expected)
            #expect(try f.persistedDraft().capabilities == (includeUser ? nil : draft))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    enum QuoteSendBoundary: CaseIterable { case batch, deniedBatch, draftFlushBeforeDenial, commitAfterDenial }

    @Test(arguments: QuoteSendBoundary.allCases)
    func quoteSendReceiptDependsOnTheCommittedUserRow(_ boundary: QuoteSendBoundary) async throws {
        try await withFixture { f in
            let id = try #require(f.original.id)
            let quote = try #require(HanlinMessageQuote(conversationID: id, messageID: f.target.id,
                text: "Original response"))
            let draft = try #require(try HanlinDraftPersistence.capabilityData(for: [], quotes: [quote]))
            f.original.input = "Original question"
            f.original.capabilityDraftData = draft
            try f.context.save()
            let answer = "Receipt fixture answer"
            var deniedAtSave = false
            var allowRecovery = false
            _ = try await f.authority.admitLegacyWrite(for: id, sceneID: f.hostContext.sceneID,
                configuration: f.configuration, modelContext: f.context, store: f.sqlite, access: f.access) {
                    [weak f] in
                    guard let f else { throw HanlinHostError.staleContext }
                    // finish sets the preview inside the mutation, just before the guarded save.
                    if !allowRecovery && boundary != .batch && f.original.infoDescription == answer {
                        deniedAtSave = true
                        throw HanlinHostError.unresolvedWrite
                    }
                }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let (composer, origin, writer) = try capturedDraftWriter(f, text: "Original question")
            composer.attachQuote(quote)
            let user = ChatMessages(role: "user", text: "Original question")
            user.quoteAttachmentsData = try JSONEncoder().encode([quote])
            let assistant = ChatMessages(role: "assistant", text: "", reasoning: "")
            let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "original")
            assistant.agentRun = coordinator.run
            var visible = f.messages
            let before = Set(visible.map(\.id))
            let admitted = before.union([user.id, assistant.id])
            try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                clearCapabilityDraft: true, quoteWriter: writer, scope: scope)
            #expect(composer.quoteSnapshot == [quote])
            #expect(try f.persistedIDs(f.original) == before)
            #expect(try f.persistedDraft().capabilities == draft)
            let projection = HanlinConversationStreamProjection(record: f.original, context: f.context,
                messages: visible, assistant: assistant, coordinator: coordinator, legacyWriteScope: scope)
            if boundary == .draftFlushBeforeDenial {
                composer.text = "New input"
                try writer.flushLatest(draft: composer, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true, temporary: false)
                #expect(composer.quoteSnapshot.isEmpty)
                #expect(try f.persistedIDs(f.original) == admitted)
            }
            projection.consume(StreamData(content: answer))
            do {
                try projection.finish()
                #expect(boundary == .batch)
            } catch HanlinHostError.unresolvedWrite {
                #expect(boundary != .batch && deniedAtSave)
            }
            #expect((projection.persistenceFailure != nil) == (boundary != .batch))
            let persisted = try f.persistedDraft()
            if boundary == .deniedBatch || boundary == .commitAfterDenial {
                #expect(try f.persistedIDs(f.original) == before)
                #expect(persisted.capabilities == draft && persisted.text == "Original question")
                // A failed save does not discard these inserts. A composer restoration
                // that triggers a fresh draft write can commit the very same user row.
                #expect(f.context.insertedModelsArray.contains { $0 === user })
                #expect(composer.quoteSnapshot == [quote])
                if boundary == .commitAfterDenial {
                    allowRecovery = true
                    try scope.perform(on: f.original, in: f.context) { save in try save() }
                    #expect(try f.persistedIDs(f.original) == admitted)
                    #expect(try f.persistedDraft().capabilities == nil)
                    #expect(composer.quoteSnapshot.isEmpty)
                }
            } else {
                #expect(try f.persistedIDs(f.original) == admitted)
                #expect(persisted.capabilities == nil)
                #expect(composer.quoteSnapshot.isEmpty)
                if boundary == .draftFlushBeforeDenial { #expect(persisted.text == "New input") }
            }
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    enum RetirementEdit: CaseIterable { case none, removeSent, removeNew, changeText }

    @Test(arguments: RetirementEdit.allCases)
    func cancellationBeforeFirstBatchPreservesOnlyAuthorizedRetirementChanges(_ edit: RetirementEdit) async throws {
        try await withFixture { f in
            try await f.admit()
            let id = try #require(f.original.id)
            let sent = try #require(HanlinMessageQuote(conversationID: id, messageID: f.target.id, text: "Original"))
            let next = try #require(HanlinMessageQuote(conversationID: id, messageID: f.laterAssistant.id, text: "Later"))
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let (composer, origin, writer) = try capturedDraftWriter(f, text: "Question")
            composer.attachQuote(sent)
            let user = ChatMessages(role: "user", text: "Question")
            user.quoteAttachmentsData = try JSONEncoder().encode([sent])
            let assistant = ChatMessages(role: "assistant", text: "", reasoning: "")
            let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "original")
            assistant.agentRun = coordinator.run
            var visible = f.messages
            try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                clearCapabilityDraft: true, quoteWriter: writer, scope: scope)
            let projection = HanlinConversationStreamProjection(record: f.original, context: f.context,
                messages: visible, assistant: assistant, coordinator: coordinator, legacyWriteScope: scope)
            composer.text = "Next draft"
            composer.attachQuote(next)
            let retirement = writer.captureRetirement(composer)
            writer.pause()
            if edit == .removeSent { composer.removeQuote(id: sent.id) }
            projection.cancel()
            try projection.requireNoPersistenceFailure()
            #expect(try f.persistedIDs(f.original).contains(user.id))
            #expect(composer.quoteSnapshot == [next])
            if edit == .removeNew { composer.removeQuote(id: next.id) }
            if edit == .changeText { composer.text = "Changed" }
            let valid = try retirement.matches(composer)
            #expect(valid == (edit == .none))
            guard valid else { return }
            try writer.flushLatest(draft: composer, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false, commitPendingConversationChanges: true)
            let stored = try f.persistedDraft()
            let expected = try HanlinDraftPersistence.capabilityData(for: [], quotes: [next])
            #expect(stored.text == "Next draft" && stored.capabilities == expected)
        }
    }

    enum QuoteHandoff: CaseIterable { case beforeCommit, retireBeforeCommit, afterCommit, independentOwner }

    @Test(arguments: [false, true], QuoteHandoff.allCases)
    func quoteCommitFollowsOnlyTheInheritedDraftAcrossHandoff(
        _ registerBeforeDeparture: Bool, _ handoff: QuoteHandoff
    ) async throws {
        try await withFixture { f in
            try await f.admit()
            let id = try #require(f.original.id)
            let other = try #require(f.foreign.id)
            let bridge = HanlinActiveComposerSessionBridge()
            let sent = try #require(HanlinMessageQuote(conversationID: id, messageID: f.target.id, text: "Original"))
            let edited = try #require(HanlinMessageQuote(conversationID: id, messageID: f.laterAssistant.id, text: "Later"))
            let original = HanlinComposerDraft()
            original.attachQuote(sent)
            var first = ChatComposerSessionBridgeTests.makeTestEndpoint(sessionID: id, message: .constant(""))
            first.chatRecord = f.original
            first.capabilityDraft = original
            bridge.expectedActiveSessionID = id
            bridge.register(endpoint: first)
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let origin = ChatTurnStateOperations.MutationOrigin(record: f.original, context: f.context,
                temporary: false, sceneID: f.hostContext.sceneID, suppliedSceneID: f.hostContext.sceneID, route: bridge)
            let writer = HanlinDraftPersistence.CapturedWriter(draft: original, record: f.original,
                context: f.context, origin: origin, scope: scope, bridge: bridge)
            try writer.resume(draft: original, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true)
            let user = ChatMessages(role: "user", text: "Question")
            user.quoteAttachmentsData = try JSONEncoder().encode([sent])
            var visible = f.messages
            try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: ChatMessages(role: "assistant"),
                chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                clearCapabilityDraft: true, quoteWriter: writer, scope: scope)
            original.attachQuote(edited)
            let second = ChatComposerSessionBridgeTests.makeTestEndpoint(sessionID: other, message: .constant(""))
            bridge.expectedActiveSessionID = other
            if registerBeforeDeparture { bridge.register(endpoint: second) }
            bridge.unregister(sessionID: id, token: first.registrationToken)
            if !registerBeforeDeparture { bridge.register(endpoint: second) }
            let fresh = HanlinComposerDraft(text: "New input")
            var back = ChatComposerSessionBridgeTests.makeTestEndpoint(sessionID: id, message: .constant(""))
            back.chatRecord = f.original
            back.capabilityDraft = fresh
            if handoff == .independentOwner {
                fresh.attachQuote(sent)
                bridge.expectedActiveSessionID = id
                bridge.register(endpoint: back)
                let independent = HanlinDraftPersistence.CapturedWriter(draft: fresh, record: f.original,
                    context: f.context, origin: origin, scope: scope, bridge: bridge)
                let retirement = independent.captureRetirement(fresh)
                try scope.perform(on: f.original, in: f.context) { save in try save() }
                #expect(original.quoteSnapshot == [edited])
                #expect(fresh.quoteSnapshot == [sent])
                #expect(bridge.perChatDrafts[id]?.quoteDraft?.quotes == [sent])
                #expect(try retirement.matches(fresh))
                fresh.removeQuote(id: sent.id)
                #expect(try !retirement.matches(fresh))
                return
            }
            if handoff == .beforeCommit || handoff == .retireBeforeCommit {
                bridge.expectedActiveSessionID = id
                bridge.register(endpoint: back)
                #expect(fresh.quoteSnapshot == [sent, edited])
                let successor = HanlinDraftPersistence.CapturedWriter(draft: fresh, record: f.original,
                    context: f.context, origin: origin, scope: scope, bridge: bridge)
                try successor.resume(draft: fresh, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true)
                if handoff == .retireBeforeCommit {
                    let retirement = successor.captureRetirement(fresh)
                    successor.pause()
                    try scope.perform(on: f.original, in: f.context) { save in try save() }
                    #expect(fresh.quoteSnapshot == [edited])
                    try #require(try retirement.matches(fresh))
                }
                try successor.flushLatest(draft: fresh, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true, temporary: false,
                    commitPendingConversationChanges: handoff == .retireBeforeCommit)
                let persisted = try f.persistedDraft()
                #expect(persisted.text == "New input")
                let expected = try HanlinDraftPersistence.capabilityData(for: [], quotes: [edited])
                #expect(persisted.capabilities == expected)
                #expect(HanlinDraftPersistence.savedAttachments(for: f.original).quotes == [edited])
            } else {
                try scope.perform(on: f.original, in: f.context) { save in try save() }
                bridge.expectedActiveSessionID = id
                bridge.register(endpoint: back)
            }
            #expect(original.quoteSnapshot == [edited])
            #expect(fresh.quoteSnapshot == [edited] && fresh.text == "New input")
            #expect(bridge.perChatDrafts[id]?.quoteDraft?.quotes == [edited])
            #expect(try f.persistedIDs(f.original).contains(user.id))
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func sendPreparationCannotAttachRowsOrClearDraftThroughAClosedCapture(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            let draft = Data("keep-original-draft".utf8)
            f.original.capabilityDraftData = draft
            try f.context.save()
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            let user = ChatMessages(role: "user", text: "Keep typed input")
            let assistant = ChatMessages(role: "assistant", text: "")
            var visible = f.messages
            do {
                try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                    clearCapabilityDraft: true, scope: scope)
                Issue.record("Send preparation borrowed a closed writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(visible.map(\.id) == f.messages.map(\.id))
            #expect(user.record == nil && assistant.record == nil)
            #expect(user.modelContext == nil && assistant.modelContext == nil)
            #expect(f.original.capabilityDraftData == draft && !f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedDraft().capabilities == draft)
        }
    }

    @Test
    func sendPreparationPreservesForeignPendingEditsAndTheUnsentRows() async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            f.foreign.name = "Unsaved independent title"
            let user = ChatMessages(role: "user", text: "Unsent original question")
            let assistant = ChatMessages(role: "assistant", text: "")
            var visible = f.messages
            let pending = Set(f.context.changedModelsArray.map { ObjectIdentifier($0) })
            do {
                try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                    clearCapabilityDraft: true, scope: scope)
                Issue.record("Send preparation accepted another writer's pending edit")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            #expect(visible.map(\.id) == f.messages.map(\.id))
            #expect(user.record == nil && assistant.record == nil)
            #expect(f.context.insertedModelsArray.isEmpty)
            #expect(Set(f.context.changedModelsArray.map { ObjectIdentifier($0) }) == pending)
            #expect(f.foreign.name == "Unsaved independent title")
            #expect(try f.persistedForeignTitle() == "Other conversation")
        }
    }

    @Test(arguments: ["attached", "duplicate new ID", "visible ID", "wrong role", "foreign history"])
    func sendPreparationRejectsReplayedOrForeignRowsBeforeMutation(_ change: String) async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let user = ChatMessages(role: "user", text: "Original question")
            var assistant = ChatMessages(role: "assistant", text: "")
            var visible = f.messages
            switch change {
            case "attached": assistant = f.target
            case "duplicate new ID": assistant.id = user.id
            case "visible ID": assistant.id = f.target.id
            case "wrong role": assistant.role = "user"
            default: visible.append(f.foreignMessage)
            }
            let before = visible.map(\.id)
            let parentBefore = assistant.record
            let contextBefore = assistant.modelContext
            do {
                try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                    clearCapabilityDraft: true, scope: scope)
                Issue.record("Send preparation accepted reused or foreign rows")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(visible.map(\.id) == before && user.record == nil && user.modelContext == nil)
            #expect(assistant.record === parentBefore && assistant.modelContext === contextBefore)
            #expect(!f.context.hasChanges)
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }

    @Test
    func detachedTemporarySendPreparationDoesNotJoinThePersistentContext() async throws {
        try await withFixture { f in
            f.foreign.name = "Preserve unsaved foreign work"
            let record = ChatRecords(id: UUID(), name: "Temporary", type: "chat")
            let old = ChatMessages(role: "user", text: "Existing temporary question", record: record)
            record.messages = [old]
            record.capabilityDraftData = Data("temporary draft".utf8)
            let user = ChatMessages(role: "user", text: "New temporary question")
            let assistant = ChatMessages(role: "assistant", text: "")
            var visible = [old]
            let closedScope = f.authority.capturedScope(for: f.original, in: f.context)
            try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                chatTemps: &visible, record: record, context: f.context, temporary: true,
                clearCapabilityDraft: true, scope: closedScope)
            #expect(visible.count == 3 && visible[1] === user && visible[2] === assistant)
            #expect(Set((record.messages ?? []).map(\.id)) == Set(visible.map(\.id)))
            #expect(user.record === record && assistant.record === record && record.capabilityDraftData == nil)
            #expect([old, user, assistant].allSatisfy { $0.modelContext == nil } && record.modelContext == nil)
            #expect(f.context.insertedModelsArray.isEmpty)
            #expect(f.foreign.name == "Preserve unsaved foreign work" && f.context.hasChanges)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }

    @Test(arguments: ["admitted", "empty", "expiredSource", "replaced", "invalidated"])
    func attachedTemporarySendPreparationRequiresTheOriginalCapture(_ admission: String) async throws {
        try await withFixture { f in
            if admission != "empty" { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch admission {
            case "expiredSource": f.sourceIsCurrent = false
            case "replaced": try await f.admit()
            case "invalidated": f.authority.invalidate()
            default: break
            }
            let assistant = ChatMessages(role: "assistant", text: "")
            var visible = f.messages
            do {
                try ChatTurnStateOperations.stageSendingMessages(user: nil, assistant: assistant,
                    chatTemps: &visible, record: f.original, context: f.context, temporary: true,
                    clearCapabilityDraft: false, scope: scope)
                #expect(admission == "admitted")
            } catch { #expect(admission != "admitted" && error as? HanlinHostError == .staleContext) }
            #expect(visible.count == f.messages.count + (admission == "admitted" ? 1 : 0))
            #expect((assistant.modelContext === f.context) == (admission == "admitted"))
            #expect((assistant.record === f.original) == (admission == "admitted"))
            #expect(f.context.hasChanges == (admission == "admitted"))
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
        }
    }

    @Test(arguments: [AdmissionFailure.expiredSource, .replaced, .invalidated])
    func theSendProjectionKeepsTheScopeCapturedBeforeItsFirstInsertion(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            try await f.admit()
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            let user = ChatMessages(role: "user", text: "Original staged question")
            let assistant = ChatMessages(role: "assistant", text: "", reasoning: "")
            let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "original")
            assistant.agentRun = coordinator.run
            var visible = f.messages
            try ChatTurnStateOperations.stageSendingMessages(user: user, assistant: assistant,
                chatTemps: &visible, record: f.original, context: f.context, temporary: false,
                clearCapabilityDraft: false, scope: scope)
            switch failure {
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            case .empty: Issue.record("Unexpected fixture case")
            }
            // Construction after a replacement must not borrow that new permit.
            let projection = HanlinConversationStreamProjection(record: f.original, context: f.context,
                messages: visible, assistant: assistant, coordinator: coordinator, legacyWriteScope: scope)
            projection.consume(StreamData(content: "Late text must remain unsaved"))
            do { try projection.finish(); Issue.record("A prepared send borrowed a later writer") }
            catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(assistant.text == "" && f.context.hasChanges)
            #expect(projection.completionStatus == "failed")
            #expect(try f.persistedIDs(f.original) == Set(f.messages.map(\.id)))
            #expect(try f.persistedIDs(f.foreign) == [f.foreignMessage.id])
        }
    }
    // The original observer/departure now share one captured writer. These cases
    // exercise its real SwiftData/PR29 boundary, not SwiftUI timing or App gestures.
    private func capturedDraftWriter(_ f: Fixture, text: String) throws -> (
        draft: HanlinComposerDraft, origin: ChatTurnStateOperations.MutationOrigin,
        writer: HanlinDraftPersistence.CapturedWriter
    ) {
        let draft = HanlinComposerDraft(text: text)
        let origin = ChatTurnStateOperations.MutationOrigin(record: f.original, context: f.context,
            temporary: false, sceneID: f.hostContext.sceneID, suppliedSceneID: f.hostContext.sceneID)
        let writer = HanlinDraftPersistence.CapturedWriter(draft: draft, record: f.original,
            context: f.context, origin: origin,
            scope: f.authority.capturedScope(for: f.original, in: f.context))
        try writer.resume(draft: draft, record: f.original, context: f.context,
            origin: origin, sceneAdmitted: true)
        return (draft, origin, writer)
    }

    @Test
    func departureFlushIncludesLatestUnqueuedTextCapabilitiesAndIntentionalEmptyDraft() async throws {
        try await withFixture { f in
            try await f.admit()
            let (draft, origin, writer) = try capturedDraftWriter(f, text: "Earlier delayed text")
            let begun = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            let pending = try #require(begun)
            // No next SwiftUI task has started for these last edits.
            let latest = "טיוטה 👋🏽 cafe\u{0301}"
            draft.text = latest
            let attachment = HanlinCapabilityAttachment(
                reference: .init(kind: .tool, sourceID: "draft-exit", capabilityID: "inspect", revision: "1"),
                title: "Original pending capability", actionID: "inspect",
                configuration: .object(["query": .string(latest)]), presentationIconKey: "magnifyingglass")
            draft.attach(attachment)
            #expect(try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false, preview: "[Draft] " + latest))
            let stored = try f.persistedDraft()
            #expect(stored.text?.utf8.elementsEqual(latest.utf8) == true)
            #expect(stored.preview?.utf8.elementsEqual(("[Draft] " + latest).utf8) == true)
            let encoded = try #require(stored.capabilities)
            #expect(try JSONDecoder().decode([HanlinCapabilityAttachment].self, from: encoded) == [attachment])
            #expect(!writer.hasPendingWrite && writer.failure == nil)
            #expect(try !writer.save(pending, draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false))
            #expect(try f.persistedDraft().text?.utf8.elementsEqual(latest.utf8) == true)

            draft.text = ""
            draft.clearCapabilities()
            #expect(try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false, preview: ""))
            let empty = try f.persistedDraft()
            #expect(empty.text == "" && empty.capabilities == nil && empty.preview == "")
            writer.pause()
            try writer.resume(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true)
            #expect(draft.text == "" && draft.capabilitySnapshot.isEmpty)
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func capturedDraftDepartureNeverBorrowsAReplacementAuthority(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            if failure != .empty { try await f.admit() }
            let (draft, origin, writer) = try capturedDraftWriter(f, text: "Unsent original capture")
            let before = try f.persistedDraft()
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            do {
                _ = try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true, temporary: false, preview: "Must not publish")
                Issue.record("The original draft borrowed a fresh authority at departure")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(writer.failure as? HanlinHostError == .staleContext)
            #expect(draft.text == "Unsent original capture" && !writer.hasPendingWrite)
            let after = try f.persistedDraft()
            #expect(after.text == before.text && after.capabilities == before.capabilities && after.preview == before.preview)
            #expect(f.original.input == before.text && !f.context.hasChanges)
            if failure == .empty || failure == .replaced {
                try await f.admit()
                writer.pause()
                try writer.resume(draft: draft, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true)
                do {
                    _ = try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                        origin: origin, sceneAdmitted: true, temporary: false)
                    Issue.record("Same-origin reappearance recaptured a replacement permit")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
                #expect(try f.persistedDraft().text == before.text)
            }
        }
    }

    @Test
    func obsoleteDraftTaskCannotPublishOrClearTheNextPendingAttempt() async throws {
        try await withFixture { f in
            try await f.admit()
            let (draft, origin, writer) = try capturedDraftWriter(f, text: "Obsolete")
            let firstValue = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            let first = try #require(firstValue)
            draft.text = "Current original text"
            let nextValue = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            let next = try #require(nextValue)
            writer.finish(first)
            #expect(writer.hasPendingWrite)
            #expect(try !writer.save(first, draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false))
            #expect(try f.persistedDraft().text != "Obsolete")
            #expect(try writer.save(next, draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false))
            writer.finish(next)
            #expect(!writer.hasPendingWrite && writer.failure == nil)
            #expect(try f.persistedDraft().text == "Current original text")

            writer.pause()
            draft.text = "Retained while covered"
            #expect(!writer.acceptsCallbacks(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true))
            let paused = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            #expect(paused == nil && writer.failure == nil)
            try writer.resume(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true)
            let resumedValue = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            let resumed = try #require(resumedValue)
            #expect(try writer.save(resumed, draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false))
            writer.finish(resumed)
            #expect(try f.persistedDraft().text == "Retained while covered")
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: ["record", "context", "draft", "scene", "suppliedScene"])
    func replacementDraftSourcePermanentlyRetiresTheOriginalCapture(_ replacement: String) async throws {
        try await withFixture { f in
            try await f.admit()
            let (draft, origin, writer) = try capturedDraftWriter(f, text: "Keep original unsent text")
            let newRecord = replacement == "record"
                ? ChatRecords(id: f.original.id, name: "Same UUID replacement", type: "chat") : f.original
            let newContext = replacement == "context" ? ModelContext(f.container) : f.context
            let newDraft = replacement == "draft" ? HanlinComposerDraft(text: draft.text) : draft
            let newOrigin = ChatTurnStateOperations.MutationOrigin(record: newRecord, context: newContext,
                temporary: false, sceneID: replacement == "scene" ? UUID() : origin.sceneID,
                suppliedSceneID: replacement == "suppliedScene" ? nil : origin.suppliedSceneID)
            do {
                try writer.resume(draft: newDraft, record: newRecord, context: newContext,
                    origin: newOrigin, sceneAdmitted: true)
                Issue.record("A replacement source reused the old draft capture")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(writer.isRetired && writer.failure as? HanlinHostError == .staleContext)
            #expect(!writer.acceptsCallbacks(draft: newDraft, record: newRecord, context: newContext,
                origin: newOrigin, sceneAdmitted: true))
            // An obsolete task has no error-recipient ownership and cannot revive the old source.
            let obsolete = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            #expect(obsolete == nil)
            do {
                try writer.resume(draft: draft, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true)
                Issue.record("Returning the old identity revived a retired writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(draft.text == "Keep original unsent text")
            #expect(try f.persistedDraft().text != draft.text && !f.context.hasChanges)
            withExtendedLifetime((newRecord, newContext, newDraft)) {}
        }
    }

    @Test
    func failedDraftSaveRetainsUnsentTextAndRecoversOnlyThroughTheSameRealWriter() async throws {
        try await withFixture { f in
            try await f.admit()
            let (draft, origin, writer) = try capturedDraftWriter(f, text: "Keep failed draft")
            let pendingValue = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            let pending = try #require(pendingValue)
            let before = try f.persistedDraft()
            f.foreign.name = "Other owner's pending edit"
            do {
                _ = try writer.save(pending, draft: draft, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true, temporary: false)
                Issue.record("The debounce flushed another owner's pending data")
            } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            writer.finish(pending)
            #expect(writer.failure as? HanlinHostError == .unresolvedWrite)
            #expect(draft.text == "Keep failed draft" && f.original.input == before.text)
            #expect(try f.persistedForeignTitle() == "Other conversation")
            writer.pause()
            try writer.resume(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true)
            #expect(writer.failure as? HanlinHostError == .unresolvedWrite)
            #expect(try !writer.save(pending, draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false))
            #expect(f.foreign.name == "Other owner's pending edit" && f.context.hasChanges)

            // The fixture's OTHER owner explicitly commits its own sole pending row.
            // Production never rolls back or flushes that row on behalf of the draft.
            #expect(f.context.changedModelsArray.count == 1)
            #expect(f.context.changedModelsArray.first.map { ObjectIdentifier($0) } == ObjectIdentifier(f.foreign))
            try f.context.save()
            draft.text = "Recovered original טיוטה"
            #expect(try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false))
            #expect(writer.failure == nil && !writer.hasPendingWrite)
            #expect(try f.persistedDraft().text == draft.text)
            #expect(try f.persistedForeignTitle() == "Other owner's pending edit")
            #expect(!f.context.hasChanges)
        }
    }

    @Test(arguments: AdmissionFailure.allCases)
    func anUnchangedDraftStillValidatesItsCapturedAuthority(_ failure: AdmissionFailure) async throws {
        try await withFixture { f in
            f.original.input = "Already stored original text"
            try f.context.save()
            if failure != .empty { try await f.admit() }
            let scope = f.authority.capturedScope(for: f.original, in: f.context)
            switch failure {
            case .empty: break
            case .expiredSource: f.sourceIsCurrent = false
            case .replaced: try await f.admit()
            case .invalidated: f.authority.invalidate()
            }
            do {
                _ = try HanlinDraftPersistence.persistOriginalDraft(text: "Already stored original text",
                    attachments: [], record: f.original, in: f.context, scope: scope)
                Issue.record("Matching values bypassed the captured writer validation")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(!f.context.hasChanges)
            #expect(try f.persistedDraft().text == "Already stored original text")
        }
    }

    @Test
    func temporaryModeInvalidatesOnlyTheDelayAndNeverRecapturesAnAttachedWriter() async throws {
        try await withFixture { f in
            try await f.admit()
            let (draft, origin, writer) = try capturedDraftWriter(f, text: "Original mode draft")
            let pendingValue = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: false)
            let pending = try #require(pendingValue)
            writer.invalidatePending()
            let temporaryPending = try writer.begin(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: true)
            #expect(temporaryPending == nil && !writer.isRetired)
            #expect(try !writer.save(pending, draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: true))
            // Preserve the original attached-row departure policy and authority.
            #expect(try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: true))
            #expect(try f.persistedDraft().text == "Original mode draft")
            try await f.admit()
            draft.text = "Must not borrow the replacement"
            do {
                _ = try writer.flushLatest(draft: draft, record: f.original, context: f.context,
                    origin: origin, sceneAdmitted: true, temporary: true)
                Issue.record("Temporary mode borrowed a new attached writer")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(try f.persistedDraft().text == "Original mode draft")
            #expect(!f.context.hasChanges)
        }
    }

    @Test
    func detachedTemporaryDraftStaysInMemoryAcrossTheOriginalCapturedFlush() async throws {
        try await withFixture { f in
            let record = ChatRecords(id: UUID(), name: "Original detached temporary draft", type: "chat")
            let draft = HanlinComposerDraft(text: "Only this temporary draft")
            let origin = ChatTurnStateOperations.MutationOrigin(record: record, context: f.context,
                temporary: false, sceneID: UUID(), suppliedSceneID: nil)
            let writer = HanlinDraftPersistence.CapturedWriter(draft: draft, record: record, context: f.context,
                origin: origin, scope: HanlinApplicationLegacyWriteAuthority.capture(for: record, in: f.context))
            try writer.resume(draft: draft, record: record, context: f.context,
                origin: origin, sceneAdmitted: true)
            f.foreign.name = "Preserve this unrelated pending change"
            #expect(try writer.flushLatest(draft: draft, record: record, context: f.context,
                origin: origin, sceneAdmitted: true, temporary: true, preview: "Ephemeral preview"))
            #expect(record.modelContext == nil && record.input == draft.text && record.infoDescription == "Ephemeral preview")
            #expect(try f.persistedForeignTitle() == "Other conversation")
            #expect(f.foreign.name == "Preserve this unrelated pending change" && f.context.hasChanges)
            do {
                _ = try writer.flushLatest(draft: draft, record: record, context: f.context,
                    origin: origin, sceneAdmitted: true, temporary: false)
                Issue.record("A mode change attached a detached temporary draft")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(record.modelContext == nil && record.input == draft.text)
        }
    }

}
