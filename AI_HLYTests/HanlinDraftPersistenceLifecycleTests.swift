import Foundation
import HanlinChatUI
import HanlinPresentationKit
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import AI_Hanlin

/// Runs the original child view's SwiftUI task in a real foreground App host.
/// These cases do not duplicate ChatView or qualify its parent alert/navigation lifecycle.
@MainActor
@Suite("Original draft SwiftUI task lifecycle", .serialized)
struct HanlinDraftPersistenceLifecycleTests {
    enum ObsoleteEntry: CaseIterable {
        case cancelledBeforeAdmission
        case retiredDuringAuthorityValidation
    }

    @MainActor
    private final class Fixture {
        let directory: URL
        let container: ModelContainer
        let context: ModelContext
        let record: ChatRecords
        let draft: HanlinComposerDraft
        let authority: HanlinApplicationLegacyWriteAuthority
        let configuration: HanlinApplicationConfiguration
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let store: HanlinSQLiteConversationStore
        var sourceIsCurrent = true
        var validationCount = 0
        var onNextValidation: (@MainActor () -> Void)?

        init(text: String) throws {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("HanlinDraftLifecycle-" + UUID().uuidString)
            self.directory = directory
            let authority = HanlinApplicationLegacyWriteAuthority()
            let configuration = HanlinApplicationConfiguration(appIdentifier: "draft-lifecycle-fixture",
                accountIdentifier: "fixture-account", workspaceIdentifier: "fixture-workspace",
                storage: .inMemory, legacyWriteAuthority: authority)
            let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let context = container.mainContext
            context.autosaveEnabled = false
            let conversationID = UUID()
            let record = ChatRecords(id: conversationID, name: "Original draft lifecycle", type: "chat")
            record.input = "Original committed draft"
            context.insert(record)
            try context.save()
            let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
            let hostContext = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
            let access = try HanlinSharedConversationAccess(verifiedContext: hostContext,
                isTemporary: false, isPrivate: false)
            self.container = container; self.context = context; self.record = record
            self.draft = HanlinComposerDraft(text: text)
            self.authority = authority; self.configuration = configuration
            self.hostContext = hostContext; self.access = access
            self.store = try HanlinSQLiteConversationStore(directory: directory, access: access)
        }

        var origin: ChatTurnStateOperations.MutationOrigin {
            .init(record: record, context: context, temporary: false,
                sceneID: hostContext.sceneID, suppliedSceneID: hostContext.sceneID)
        }

        func admit() async throws {
            let conversationID = try #require(record.id)
            _ = try await authority.admitLegacyWrite(for: conversationID, sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: store, access: access) { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                validationCount += 1
                let action = onNextValidation
                onNextValidation = nil
                action?()
                guard sourceIsCurrent else { throw HanlinHostError.staleContext }
            }
        }

        func writer() -> HanlinDraftPersistence.CapturedWriter {
            .init(draft: draft, record: record, context: context, origin: origin,
                scope: authority.capturedScope(for: record, in: context))
        }

        func persistedDraft() throws -> (text: String?, capabilities: Data?) {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = record.id
            let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
            let stored = try #require(rows.count == 1 ? rows.first : nil)
            try #require(stored.persistentModelID == record.persistentModelID)
            return withExtendedLifetime(reader) { (stored.input, stored.capabilityDraftData) }
        }

        func persistedText() throws -> String? { try persistedDraft().text }

        func close() {
            onNextValidation = nil
            authority.invalidate()
            try? FileManager.default.removeItem(at: directory)
        }
    }

    @MainActor
    private final class Probe {
        struct Failure {
            let recipientID: UUID
            let writerID: UUID
            let error: HanlinHostError?
        }

        var events: [HanlinDraftPersistenceTaskEvent] = []
        var failures: [Failure] = []
        var onEntry: (@MainActor (UUID) -> Void)?
        // Retain the actual UIView, so allocator reuse cannot fake mount identity.
        var nativeViews: [UIView] = []
        var updates = 0

        func observe(_ event: HanlinDraftPersistenceTaskEvent) {
            events.append(event)
            if case .entered(let activationID) = event { onEntry?(activationID) }
        }

        func finished(_ activationID: UUID) -> Bool {
            events.contains(.finished(activationID: activationID))
        }
    }

    private struct MountWitness: UIViewRepresentable {
        let probe: Probe

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            probe.nativeViews.append(view)
            return view
        }

        func updateUIView(_ uiView: UIView, context: Context) {
            probe.updates += 1
        }
    }

    @Test
    func anEnteredPausedTaskRestartsThroughTheOriginalActivationEpoch() async throws {
        let fixture = try Fixture(text: "טיוטה אחרונה 👋🏽 cafe\u{0301}")
        defer { fixture.close() }
        try await fixture.admit()
        let writer = fixture.writer() // Deliberately not resumed before the actual child task.
        let activation = UUID(), resumedActivation = UUID(), recipient = UUID()
        let probe = Probe()
        let validationBeforeMount = fixture.validationCount

        try await withHost { host, window in
            install(fixture, writer: writer, activation: activation, recipient: recipient,
                probe: probe, in: host)
            try await waitForWitness { probe.finished(activation) }
            #expect(probe.events == [.entered(activationID: activation), .finished(activationID: activation)])
            #expect(fixture.validationCount == validationBeforeMount)
            #expect(!writer.hasPendingWrite && writer.failure == nil && probe.failures.isEmpty)
            #expect(try fixture.persistedText() == "Original committed draft")
            let native = try #require(probe.nativeViews.first)
            try #require(probe.nativeViews.count == 1 && native.window === window)

            try writer.resume(draft: fixture.draft, record: fixture.record, context: fixture.context,
                origin: fixture.origin, sceneAdmitted: true)
            // An ordinary same-input graph update must not masquerade as a new task.
            let priorUpdates = probe.updates
            install(fixture, writer: writer, activation: activation, recipient: recipient,
                probe: probe, in: host)
            try await waitForWitness { probe.updates > priorUpdates }
            install(fixture, writer: writer, activation: resumedActivation, recipient: recipient,
                probe: probe, in: host)
            try await waitForWitness { probe.finished(resumedActivation) }

            #expect(probe.events == [
                .entered(activationID: activation), .finished(activationID: activation),
                .entered(activationID: resumedActivation), .finished(activationID: resumedActivation)
            ])
            #expect(probe.nativeViews.count == 1 && probe.nativeViews.first === native)
            #expect(native.window === window && host.view.window === window)
            #expect(try fixture.persistedText()?.utf8.elementsEqual(fixture.draft.text.utf8) == true)
            #expect(!fixture.context.hasChanges && !writer.hasPendingWrite)
            #expect(writer.failure == nil && probe.failures.isEmpty)
        }
    }

    @Test
    func quoteOnlyDraftSurvivesReopeningTheStoreAndKeepsExactRenderedOffsets() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configuration = ModelConfiguration(url: directory.appendingPathComponent("quotes.store"), cloudKitDatabase: .none)
        let id = UUID()
        let rendered = "ABC 👩🏽‍💻 שלום e\u{301} / שלום"
        let excerpt = "👩🏽‍💻 שלום e\u{301}"
        let quote = try #require(HanlinMessageQuote(conversationID: id, messageID: UUID(),
            text: excerpt, sourceBlockID: "block", sourcePartID: "part", renderedText: rendered,
            range: (rendered as NSString).range(of: excerpt)))
        do {
            let store = try ModelContainer(for: ChatRecords.self, ChatMessages.self, configurations: configuration)
            let context = store.mainContext
            context.autosaveEnabled = false
            let row = ChatRecords(id: id, name: "Quote", type: "chat")
            row.messages = [ChatMessages(id: quote.messageID, role: "assistant", text: rendered)]
            context.insert(row)
            try context.save()
            let authority = HanlinApplicationLegacyWriteAuthority.capture(for: row, in: context)
            try HanlinDraftPersistence.persistOriginalDraft(text: "", attachments: [], quotes: [quote],
                record: row, in: context, scope: authority)
        }
        let reopened = try ModelContainer(for: ChatRecords.self, ChatMessages.self, configurations: configuration)
        let row = try #require(try reopened.mainContext.fetch(FetchDescriptor<ChatRecords>()).first)
        let saved = HanlinDraftPersistence.savedAttachments(for: row)
        #expect(saved.capabilities.isEmpty && saved.quotes == [quote])
        #expect(saved.quotes.first?.hasExactRenderedRange == true)
        #expect(saved.quotes.first?.text.utf16.elementsEqual(excerpt.utf16) == true)
        let other = ChatRecords(id: UUID(), name: "Other", type: "chat")
        other.capabilityDraftData = row.capabilityDraftData
        #expect(HanlinDraftPersistence.savedAttachments(for: other).quotes.isEmpty)
        let attachment = HanlinCapabilityAttachment(
            reference: .init(kind: .tool, sourceID: "fixture", capabilityID: "read"), title: "Read")
        row.capabilityDraftData = try JSONEncoder().encode([attachment])
        #expect(HanlinDraftPersistence.savedAttachments(for: row).capabilities == [attachment])
        row.capabilityDraftData = try HanlinDraftPersistence.capabilityData(for: [attachment], quotes: [quote])
        let mixed = HanlinDraftPersistence.savedAttachments(for: row)
        #expect(mixed.capabilities == [attachment] && mixed.quotes == [quote])
        let removed = try #require(HanlinMessageQuote(conversationID: id, messageID: UUID(), text: "removed"))
        row.capabilityDraftData = try HanlinDraftPersistence.capabilityData(for: [attachment], quotes: [removed, quote])
        #expect(HanlinDraftPersistence.liveQuotes([removed, quote], in: row) == [quote])
        try HanlinDraftPersistence.removeStoredQuotes(from: row, messageIDs: [removed.messageID])
        let kept = try HanlinDraftPersistence.capabilityData(for: [attachment], quotes: [quote])
        #expect(row.capabilityDraftData == kept)
        try HanlinDraftPersistence.removeStoredQuotes(from: row)
        let legacy = try HanlinDraftPersistence.capabilityData(for: [attachment])
        #expect(row.capabilityDraftData == legacy)
    }

    @Test
    func unknownAttachmentVersionSurvivesAutosaveAndTextOnlyDeparture() async throws {
        let fixture = try Fixture(text: "Original committed draft")
        defer { fixture.close() }
        let bytes = Data(#"{"version":42,"capabilities":[],"quotes":[],"future":"opaque"}"#.utf8)
        fixture.record.capabilityDraftData = bytes
        try fixture.context.save()
        try await fixture.admit()
        let saved = HanlinDraftPersistence.savedAttachments(for: fixture.record)
        #expect(saved.capabilities.isEmpty && saved.quotes.isEmpty)
        let writer = fixture.writer()
        let origin = fixture.origin
        try writer.resume(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true)
        let pending = try #require(try writer.begin(draft: fixture.draft, record: fixture.record,
            context: fixture.context, origin: origin, sceneAdmitted: true, temporary: false))
        try writer.save(pending, draft: fixture.draft, record: fixture.record,
            context: fixture.context, origin: origin, sceneAdmitted: true, temporary: false)
        writer.finish(pending)
        #expect(try fixture.persistedDraft().capabilities == bytes)
        fixture.draft.text = "טקסט בלבד 🐳"
        try writer.flushLatest(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true, temporary: false, commitPendingConversationChanges: true)
        let result = try fixture.persistedDraft()
        #expect(result.text == fixture.draft.text && result.capabilities == bytes)
        fixture.draft.capabilityAttachments = [HanlinCapabilityAttachment(
            reference: .init(kind: .tool, sourceID: "cache", capabilityID: "read"), title: "Replayed")]
        try writer.flushLatest(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true, temporary: false)
        #expect(try fixture.persistedDraft().capabilities == bytes)
    }

    @Test
    func removingLastQuoteInvalidatesDelayedSaveAndFlushesAnEmptyDraft() async throws {
        let fixture = try Fixture(text: "")
        defer { fixture.close() }
        let source = ChatMessages(role: "assistant", text: "שלום 🐳 edited", record: fixture.record)
        fixture.context.insert(source)
        try fixture.context.save()
        try await fixture.admit()
        let writer = fixture.writer()
        let origin = fixture.origin
        try writer.resume(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true)
        let id = try #require(fixture.record.id)
        let quote = try #require(HanlinMessageQuote(conversationID: id, messageID: source.id, text: "שלום 🐳"))
        fixture.draft.attachQuote(quote)
        try writer.flushLatest(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true, temporary: false)
        let original = try #require(try fixture.persistedDraft().capabilities)
        fixture.draft.removeQuote(id: quote.id)
        let edited = try #require(HanlinMessageQuote(conversationID: id, messageID: quote.messageID, text: "edited"))
        fixture.draft.attachQuote(edited)
        let pending = try #require(try writer.begin(draft: fixture.draft, record: fixture.record,
            context: fixture.context, origin: origin, sceneAdmitted: true, temporary: false))
        fixture.onNextValidation = { fixture.draft.removeQuote(id: edited.id) }
        let changed = try writer.save(pending, draft: fixture.draft, record: fixture.record,
            context: fixture.context, origin: origin, sceneAdmitted: true, temporary: false)
        #expect(!changed)
        #expect(fixture.draft.hasEditedQuotes && fixture.draft.quotes.isEmpty)
        #expect(try fixture.persistedDraft().capabilities == original)
        try writer.flushLatest(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true, temporary: false)
        #expect(try fixture.persistedDraft().capabilities == nil)
    }

    @Test(arguments: [false, true])
    func aBlockedBackgroundFlushKeepsOnlyTheMatchingDelayedCapabilityDraft(_ editsCapability: Bool) async throws {
        let fixture = try Fixture(text: "")
        defer { fixture.close() }
        fixture.record.input = ""
        let foreign = ChatRecords(name: "Other conversation", type: "chat")
        fixture.context.insert(foreign)
        try fixture.context.save()
        try await fixture.admit()
        let writer = fixture.writer()
        let origin = fixture.origin
        try writer.resume(draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true)

        let attachment = HanlinCapabilityAttachment(
            reference: .init(kind: .tool, sourceID: "draft-lifecycle", capabilityID: "inspect", revision: "1"),
            title: "Draft capability", configuration: .object(["query": .string("Original fixture value")]))
        fixture.draft.attach(attachment)
        let pending = try #require(try writer.begin(draft: fixture.draft, record: fixture.record,
            context: fixture.context, origin: origin, sceneAdmitted: true, temporary: false))
        let revision = fixture.draft.snapshot.revision
        if editsCapability {
            var edited = attachment
            edited.setValue(.string("New fixture value"), forKey: "query")
            fixture.draft.updateCapability(edited)
        }
        #expect(fixture.draft.snapshot.revision == revision)

        // The real authority refuses to flush an unrelated pending conversation.
        foreign.name = "Independent pending edit"
        #expect(throws: HanlinHostError.unresolvedWrite) {
            try writer.flushLatest(draft: fixture.draft, record: fixture.record, context: fixture.context,
                origin: origin, sceneAdmitted: true, temporary: false)
        }
        #expect(try fixture.persistedDraft().capabilities == nil)
        #expect(writer.hasPendingWrite == !editsCapability)
        let changed = fixture.context.changedModelsArray
        try #require(changed.count == 1 && changed.first.map { ObjectIdentifier($0) } == ObjectIdentifier(foreign))
        // Only the fixture's independent owner settles its pending edit.
        try fixture.context.save()

        let saved = try writer.save(pending, draft: fixture.draft, record: fixture.record, context: fixture.context,
            origin: origin, sceneAdmitted: true, temporary: false)
        writer.finish(pending)
        #expect(saved == !editsCapability)
        let stored = try fixture.persistedDraft()
        #expect(stored.text == "")
        if editsCapability {
            #expect(stored.capabilities == nil)
        } else {
            let bytes = try #require(stored.capabilities)
            #expect(try JSONDecoder().decode([HanlinCapabilityAttachment].self, from: bytes) == [attachment])
            #expect(writer.failure == nil)
        }
        #expect(!writer.hasPendingWrite)
    }

    @Test(arguments: ObsoleteEntry.allCases)
    func anObsoleteOriginalTaskCannotDeliverAnErrorToAnotherRecipient(_ boundary: ObsoleteEntry) async throws {
        let old = try Fixture(text: "Retain this unsent original draft")
        let current = try Fixture(text: "Retain the replacement's own draft")
        defer { old.close(); current.close() }
        try await old.admit()
        try await current.admit()
        let oldWriter = old.writer(), currentWriter = current.writer()
        try oldWriter.resume(draft: old.draft, record: old.record, context: old.context,
            origin: old.origin, sceneAdmitted: true)
        try currentWriter.resume(draft: current.draft, record: current.record, context: current.context,
            origin: current.origin, sceneAdmitted: true)
        let oldActivation = UUID(), currentActivation = UUID()
        let oldRecipient = UUID(), currentRecipient = UUID()
        let probe = Probe()
        let validationBeforeEntry = old.validationCount
        var cancelledTheActualTask = false
        var retiredAtActualValidation = false

        switch boundary {
        case .cancelledBeforeAdmission:
            old.sourceIsCurrent = false
            probe.onEntry = { id in
                guard id == oldActivation else { return }
                // This is the actual task started by the original SwiftUI modifier.
                withUnsafeCurrentTask { task in
                    task?.cancel()
                    cancelledTheActualTask = task?.isCancelled == true
                }
            }
        case .retiredDuringAuthorityValidation:
            old.onNextValidation = {
                retiredAtActualValidation = true
                oldWriter.retire()
                old.sourceIsCurrent = false
            }
        }

        try await withHost { host, window in
            install(old, writer: oldWriter, activation: oldActivation, recipient: oldRecipient,
                probe: probe, in: host)
            try await waitForWitness { probe.finished(oldActivation) }
            #expect(probe.events == [.entered(activationID: oldActivation), .finished(activationID: oldActivation)])
            #expect(probe.failures.isEmpty && !oldWriter.hasPendingWrite)
            #expect(try old.persistedText() == "Original committed draft")
            #expect(old.draft.text == "Retain this unsent original draft" && !old.context.hasChanges)
            switch boundary {
            case .cancelledBeforeAdmission:
                #expect(cancelledTheActualTask && old.validationCount == validationBeforeEntry)
                #expect(oldWriter.failure == nil)
            case .retiredDuringAuthorityValidation:
                #expect(retiredAtActualValidation && old.validationCount > validationBeforeEntry)
                #expect(oldWriter.isRetired && oldWriter.failure as? HanlinHostError == .staleContext)
            }

            // Prove the real callback still reports a CURRENT begin failure before Pending exists.
            probe.onEntry = nil
            current.sourceIsCurrent = false
            install(current, writer: currentWriter, activation: currentActivation, recipient: currentRecipient,
                probe: probe, in: host)
            try await waitForWitness { probe.finished(currentActivation) }
            try #require(probe.failures.count == 1)
            let failure = try #require(probe.failures.first)
            #expect(failure.recipientID == currentRecipient && failure.writerID == currentWriter.id)
            #expect(failure.recipientID != oldRecipient && failure.error == .staleContext)
            #expect(currentWriter.failure as? HanlinHostError == .staleContext)
            #expect(!currentWriter.hasPendingWrite && !current.context.hasChanges)
            #expect(try current.persistedText() == "Original committed draft")
            #expect(current.draft.text == "Retain the replacement's own draft")
            #expect(probe.events == [
                .entered(activationID: oldActivation), .finished(activationID: oldActivation),
                .entered(activationID: currentActivation), .finished(activationID: currentActivation)
            ])
            #expect(window.isKeyWindow && !window.isHidden && host.view.window === window)
        }
    }

    private func install(_ fixture: Fixture, writer: HanlinDraftPersistence.CapturedWriter,
                         activation: UUID, recipient: UUID, probe: Probe,
                         in host: UIHostingController<AnyView>) {
        // The only persistence view here is the original production component.
        host.rootView = AnyView(HanlinDraftPersistence(draft: fixture.draft, record: fixture.record,
            temporary: false, writer: writer, activationID: activation, origin: fixture.origin,
            sceneAdmitted: true, onFailure: { [probe] writerID, error in
                probe.failures.append(.init(recipientID: recipient, writerID: writerID,
                    error: error as? HanlinHostError))
            })
            .environment(\.modelContext, fixture.context)
            .environment(\.hanlinDraftPersistenceTaskObserver, { [probe] event in probe.observe(event) })
            .background(MountWitness(probe: probe)))
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
    }

    private func waitForWitness(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(predicate(), "The original lifecycle witness did not arrive within the fixed deadline.")
    }

    private func withHost(
        _ operation: @MainActor (UIHostingController<AnyView>, UIWindow) async throws -> Void
    ) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        window.rootViewController = host
        host.loadViewIfNeeded()
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.rootView = AnyView(EmptyView())
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window)
        try await operation(host, window)
    }
}
