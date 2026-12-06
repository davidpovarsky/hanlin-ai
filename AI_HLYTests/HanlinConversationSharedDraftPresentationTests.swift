import Foundation
import HanlinChatUI
import HanlinExtensionContracts
import HanlinScriptStore
import SwiftData
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import AI_Hanlin

@MainActor
@Suite("Original mounted Composer Share batch presentation", .serialized)
struct HanlinConversationSharedDraftPresentationTests {
    @Test
    func realBatchPreservesCurrentNativeTextAndFilesWithoutSending() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let batch = try Batch()
        defer { batch.removeOwnedFiles(fixture.documents) }
        fixture.onValidation = { count in
            if count == 2 { fixture.draft.text = "Typed during preparation שלום" }
        }

        try await fixture.presentation.appendSharedBatch(batch.id)

        #expect(fixture.validationCount == 2)
        #expect(fixture.draft.text == "Typed during preparation שלום\n\n" + batch.text)
        #expect(fixture.documents.count == 1)
        let copied = try #require(fixture.documents.first)
        #expect(try Data(contentsOf: copied) == batch.bytes)
        #expect(copied != batch.source)
        #expect(try batch.store.batch(batch.id) == batch.committed)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
        #expect(fixture.record.messages?.isEmpty != false)
    }

    @Test
    func replacingSameConversationMountDiscardsCopyAndAllowsExplicitRetry() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let batch = try Batch()
        defer { batch.removeOwnedFiles(fixture.documents) }
        let before = try preparedDirectories()
        fixture.onValidation = { count in
            if count == 2 {
                fixture.presentation.bridge.register(endpoint: fixture.endpoint(token: UUID()))
            }
        }

        do {
            try await fixture.presentation.appendSharedBatch(batch.id)
            Issue.record("A replaced mount received the preceding owner's prepared content")
        } catch is CancellationError { }

        #expect(fixture.documents.isEmpty)
        #expect(fixture.draft.text == Fixture.initialText)
        #expect(try preparedDirectories() == before)
        #expect(try batch.store.batch(batch.id) == batch.committed)
        fixture.onValidation = nil
        try await fixture.presentation.appendSharedBatch(batch.id)
        #expect(fixture.documents.count == 1)
        #expect(fixture.draft.text == Fixture.initialText + "\n\n" + batch.text)
        #expect(fixture.sendCount == 0)
    }

    @Test
    func capacityChangeDuringPreparationPreservesLatestDraftAndDiscardsCopy() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let batch = try Batch()
        defer { batch.removeOwnedFiles(fixture.documents) }
        let before = try preparedDirectories()
        let occupied = (0..<5).map { URL(filePath: "/existing/attachment-\($0).txt") }
        fixture.onValidation = { count in
            if count == 2 {
                fixture.documents = occupied
                fixture.draft.text = "Latest untouched draft"
            }
        }

        do {
            try await fixture.presentation.appendSharedBatch(batch.id)
            Issue.record("The original five-file policy was exceeded after preparation")
        } catch ChavrusaShareDraftError.fileLimit { }

        #expect(fixture.documents == occupied)
        #expect(fixture.draft.text == "Latest untouched draft")
        #expect(try preparedDirectories() == before)
        #expect(try batch.store.batch(batch.id) == batch.committed)
        #expect(fixture.sendCount == 0)
    }

    @Test
    func actualTaskCancellationAfterPreparationDiscardsOnlyItsOwnedCopy() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let batch = try Batch()
        defer { batch.removeOwnedFiles(fixture.documents) }
        let before = try preparedDirectories()
        fixture.onValidation = { count in
            if count == 2 { withUnsafeCurrentTask { $0?.cancel() } }
        }

        let operation = Task { @MainActor in
            try await fixture.presentation.appendSharedBatch(batch.id)
        }
        do {
            try await operation.value
            Issue.record("Cancellation after preparation changed the mounted draft")
        } catch is CancellationError { }

        #expect(operation.isCancelled)
        #expect(fixture.documents.isEmpty && fixture.draft.text == Fixture.initialText)
        #expect(try preparedDirectories() == before)
        #expect(try batch.store.batch(batch.id) == batch.committed)
        #expect(try Data(contentsOf: batch.store.ownedFile(batchID: batch.id, itemID: batch.file.id)) == batch.bytes)
        #expect(fixture.sendCount == 0 && fixture.cancelCount == 0)
    }

    @Test
    func unmountedPresentationCannotPrepareOrSendARealBatch() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let batch = try Batch()
        defer { batch.removeOwnedFiles(fixture.documents) }
        let before = try preparedDirectories()
        fixture.presentation.bridge.unregister(sessionID: fixture.id, token: fixture.token)

        do {
            try await fixture.presentation.appendSharedBatch(batch.id)
            Issue.record("An unmounted presentation accepted shared content")
        } catch is CancellationError { }

        #expect(fixture.validationCount == 0)
        #expect(fixture.documents.isEmpty && fixture.draft.text == Fixture.initialText)
        #expect(try preparedDirectories() == before)
        #expect(try batch.store.batch(batch.id) == batch.committed)
        #expect(fixture.sendCount == 0)
    }

    @Test
    func sameIdentifierFromAnotherModelOwnerCannotReceiveSharedContent() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let batch = try Batch()
        defer { batch.removeOwnedFiles(fixture.documents) }
        let before = try preparedDirectories()
        let foreignRecord = ChatRecords(id: fixture.id, name: "Different original row owner", type: "chat")
        fixture.presentation.bridge.register(endpoint: fixture.endpoint(record: foreignRecord, token: UUID()))

        do {
            try await fixture.presentation.appendSharedBatch(batch.id)
            Issue.record("An equal UUID was used in place of the original model owner")
        } catch is CancellationError { }

        #expect(fixture.documents.isEmpty && fixture.draft.text == Fixture.initialText)
        #expect(try preparedDirectories() == before)
        #expect(try batch.store.batch(batch.id) == batch.committed)
        #expect(fixture.sendCount == 0)
    }

    private func preparedDirectories() throws -> Set<URL> {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SharedChatAttachments", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        return Set(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil))
    }

    @MainActor
    private final class Fixture {
        static let initialText = "Unsent original draft"
        let application: HanlinApplicationContext
        let id = UUID()
        let token = UUID()
        let record: ChatRecords
        let presentation: HanlinConversationPresentation
        let draft = HanlinComposerDraft()
        var documents: [URL] = []
        var isResponding = false
        var validationCount = 0
        var sendCount = 0
        var cancelCount = 0
        var onValidation: ((Int) throws -> Void)?

        init() throws {
            // The native host owns the real original application context.
            // Tests insert and later remove only this uniquely identified row.
            application = try #require(HanlinApplicationContextRegistry.soleContext())
            record = ChatRecords(id: id, name: "Share presentation " + id.uuidString, type: "chat")
            application.modelContainer.mainContext.insert(record)
            try application.modelContainer.mainContext.save()
            presentation = try HanlinConversationPresentation(context: application, conversationID: id)
            draft.text = Self.initialText
            presentation.bridge.register(endpoint: endpoint())
        }

        func endpoint(record suppliedRecord: ChatRecords? = nil, token suppliedToken: UUID? = nil)
            -> HanlinActiveComposerSessionBridge.Endpoint {
            .init(
                sessionID: id, registrationToken: suppliedToken ?? token,
                isReadyToSend: false, chatRecord: suppliedRecord ?? record, modelTemp: [],
                temporaryRecord: false, respondIndex: 0,
                selectedModelIndex: .constant(0),
                showScrollToBottomButton: .constant(false), needScrollToBottomButton: .constant(false),
                isMultiSelectMode: .constant(false), selectedMessageIDs: .constant([]), chatTemps: .constant([]),
                showTemperatureSlider: .constant(false), temperature: .constant(0.7),
                showTopPSlider: .constant(false), topP: .constant(0.95),
                showMaxTokensSlider: .constant(false), maxTokens: .constant(2048),
                showMaxMessagesNumSlider: .constant(false), maxMessagesNum: .constant(12),
                // The original explicit getter must win an older render value.
                message: Binding(get: { "Previous rendered draft" }, set: { self.draft.text = $0 }),
                selectedImages: .constant([]),
                selectedDocumentURLs: Binding(get: { self.documents }, set: { self.documents = $0 }),
                selectedURLs: .constant([]), selectedPrompts: .constant([]), showPhotoSourceOptions: .constant(false),
                showModelSuggestions: .constant(false), filteredModels: .constant([]),
                isResponding: Binding(get: { self.isResponding }, set: { self.isResponding = $0 }),
                isFeedBack: .constant(false), ifKnowledge: .constant(false), ifSearch: .constant(false),
                ifToolUse: .constant(false), ifThink: .constant(false), ifAudio: .constant(false),
                ifPlanning: .constant(false), thinkingLength: .constant(0),
                showKnowledgeAlert: .constant(false), knowledgeAlertMessage: .constant(""),
                showSearchAlert: .constant(false), selectedImageSize: .constant("square"),
                imageReversePrompt: .constant(""), onSelectModel: { _ in },
                onSendUser: { self.sendCount += 1 }, onSendObserve: { self.sendCount += 1 },
                onCancel: { self.cancelCount += 1 }, readCurrentMessageState: { self.draft.snapshot },
                capabilityDraft: draft, validateInputOwner: {
                    self.validationCount += 1
                    try self.onValidation?(self.validationCount)
                }
            )
        }

        func close() {
            onValidation = nil
            if let current = presentation.bridge.activeEndpoint {
                presentation.bridge.unregister(sessionID: current.sessionID, token: current.registrationToken)
            }
            application.modelContainer.mainContext.delete(record)
            try? application.modelContainer.mainContext.save()
        }
    }

    @MainActor
    private struct Batch {
        let store: HanlinShareInboxStore
        let id: UUID
        let source: URL
        let text: String
        let bytes: Data
        let file: HanlinShareItem
        let committed: HanlinShareBatch

        init() throws {
            let configuration = HanlinExtensionHostConfiguration.hanlin
            let group = try #require(FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: configuration.requireAppGroupIdentifier()))
            store = try HanlinShareInboxStore(
                container: configuration.storageContainer(in: group, createIfNeeded: true))
            id = try store.begin()
            text = "Shared source data שלום " + id.uuidString
            bytes = Data(("Owned Share presentation bytes " + id.uuidString).utf8)
            source = FileManager.default.temporaryDirectory
                .appending(path: "share-presentation-" + id.uuidString + ".txt")
            try bytes.write(to: source)
            file = try store.copyFile(source, batchID: id, ordinal: 1,
                typeIdentifier: UTType.plainText.identifier, suggestedName: source.lastPathComponent)
            committed = try store.commit(id, items: [
                .text(text, ordinal: 0, typeIdentifier: UTType.plainText.identifier), file
            ])
        }

        func removeOwnedFiles(_ preparedFiles: [URL]) {
            for url in preparedFiles where url.lastPathComponent == source.lastPathComponent {
                let root = url.deletingLastPathComponent().deletingLastPathComponent()
                guard root.deletingLastPathComponent().lastPathComponent == "SharedChatAttachments",
                      UUID(uuidString: root.lastPathComponent) != nil,
                      (try? Data(contentsOf: url)) == bytes else { continue }
                try? FileManager.default.removeItem(at: root)
            }
            try? FileManager.default.removeItem(at: source)
            try? FileManager.default.removeItem(at: store.directory.appending(path: "Batches")
                .appending(path: id.uuidString.lowercased()))
            try? store.abort(id)
        }
    }
}
