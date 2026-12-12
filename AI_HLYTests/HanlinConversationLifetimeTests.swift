import Foundation
import HanlinChatUI
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPresentationKit
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import AI_Hanlin

/// Contract cases use the original app context/owner; the mount case uses the
/// real original ChatView. Snapshot cases use the original queue and store.
/// These tests do not attest model/media/network acceptance or replace native59.
@MainActor
@Suite("Original displayed conversation terminal lifetime", .serialized)
struct HanlinConversationLifetimeTests {
    @MainActor private final class Source {
        var current = true
        var finalWriteAuthorityIsCurrent = true
        var finalWriteChecks = 0
    }
    @MainActor private final class Signal {
        private var fired = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if fired { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func fire() {
            fired = true
            let pending = waiters
            waiters.removeAll()
            for waiter in pending { waiter.resume() }
        }
    }

    @MainActor private final class AppFixture {
        let application: HanlinApplicationContext
        let record: ChatRecords
        let owner = HanlinAppAgentSessionOwner()
        let sceneID = UUID()
        let source = Source()
        let lifetime: HanlinConversationLifetime

        init(separateFinalWriteAuthority: Bool = false) throws {
            application = try #require(HanlinApplicationContextRegistry.soleContext())
            record = ChatRecords(id: UUID(), name: "Owned lifetime fixture", type: "chat")
            let context = application.modelContainer.mainContext
            context.insert(record)
            try context.save()
            let source = source
            let finalWriteAuthority: (@MainActor () throws -> Void)?
            if separateFinalWriteAuthority {
                finalWriteAuthority = {
                    source.finalWriteChecks += 1
                    guard source.finalWriteAuthorityIsCurrent else { throw HanlinHostError.staleContext }
                }
            } else { finalWriteAuthority = nil }
            lifetime = try .init(context: application, conversationID: #require(record.id),
                executionSceneID: sceneID, validateFinalWriteAuthority: finalWriteAuthority,
                validateSource: {
                    guard source.current else { throw HanlinHostError.staleContext }
                })
        }

        func bind(retire: @escaping @MainActor () -> HanlinConversationLifetime.TerminalDrain = { {} }) throws {
            try lifetime.bind(owner: owner, sourceID: sceneID, record: record,
                modelContext: application.modelContainer.mainContext, sceneID: sceneID,
                validate: { [source] in
                    guard source.current else { throw HanlinHostError.staleContext }
                }, retire: retire)
        }

        func removeOwnedRow() {
            application.modelContainer.mainContext.delete(record)
            try? application.modelContainer.mainContext.save()
        }
    }

    private func withApp(separateFinalWriteAuthority: Bool = false,
        _ operation: (AppFixture) async throws -> Void) async throws {
        let fixture = try AppFixture(separateFinalWriteAuthority: separateFinalWriteAuthority)
        defer { fixture.removeOwnedRow() }
        do { try await operation(fixture) }
        catch {
            let original = error
            try? await fixture.lifetime.invalidateAndDrain()
            throw original
        }
        // Tests that assert a retained failure still drain their original work.
        try? await fixture.lifetime.invalidateAndDrain()
    }

    /// Uses the original Application registry and the actual ChatView @State
    /// owner; these cases cannot pass through a standalone lifetime-only binding.
    private func withMountedConversation(_ f: AppFixture,
        operation: () async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let host = UIHostingController(rootView: HanlinConversationView(lifetime: f.lifetime))
        window.rootViewController = host
        host.loadViewIfNeeded()
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        let deadline = Date().addingTimeInterval(10)
        while !f.lifetime.isBound, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(f.lifetime.isBound && host.view.window === window && window.isKeyWindow)
        try f.lifetime.validateMountedSource()
        #expect(!f.lifetime.admits(owner: f.owner, sourceID: f.sceneID))
        try await operation()
    }

    @Test
    func realConversationRetirementUsesTheStillValidCanonicalFinalWriter() async throws {
        try await withApp(separateFinalWriteAuthority: true) { f in
            try await withMountedConversation(f) {
                // The original Kit/surface closes BEFORE it invokes its retirement callback.
                f.source.current = false
                #expect(throws: HanlinHostError.staleContext) { try f.lifetime.validateMountedSource() }
                try await f.lifetime.invalidateAndDrain()
                try await f.lifetime.invalidateAndDrain()
                #expect(f.lifetime.isInvalidated && f.source.finalWriteChecks == 1)
                #expect(throws: HanlinHostError.staleContext) { try f.lifetime.validateSource() }
            }
        }
    }

    @Test
    func realConversationRetirementRetainsARevokedCanonicalWriterFailure() async throws {
        try await withApp(separateFinalWriteAuthority: true) { f in
            try await withMountedConversation(f) {
                f.source.current = false
                f.source.finalWriteAuthorityIsCurrent = false
                do {
                    try await f.lifetime.invalidateAndDrain()
                    Issue.record("A retired view committed with revoked canonical authority")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
                #expect(f.source.finalWriteChecks == 1)
                f.source.finalWriteAuthorityIsCurrent = true
                do {
                    try await f.lifetime.invalidateAndDrain()
                    Issue.record("A failed captured writer was replaced by a later valid authority")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
                #expect(f.source.finalWriteChecks == 1)
            }
        }
    }

    @Test
    func realConversationWithoutSeparateAuthorityPreservesStrictSourceRetirement() async throws {
        try await withApp { f in
            try await withMountedConversation(f) {
                f.source.current = false
                for _ in 0..<2 {
                    do {
                        try await f.lifetime.invalidateAndDrain()
                        Issue.record("The default final writer ignored a retired embedding source")
                    } catch { #expect(error as? HanlinHostError == .staleContext) }
                }
                #expect(f.source.finalWriteChecks == 0)
            }
        }
    }

    @Test
    func configuredSourceIsNotAMountedOwnerAndCannotBeAdoptedByAnotherOwner() async throws {
        try await withApp { f in
            try f.lifetime.validateSource()
            #expect(!f.lifetime.isBound)
            #expect(throws: HanlinHostError.staleContext) { try f.lifetime.validateMountedSource() }
            try f.bind()
            try f.lifetime.validateMountedSource()
            let other = HanlinAppAgentSessionOwner()
            #expect(throws: HanlinHostError.staleContext) {
                try f.lifetime.bind(owner: other, sourceID: f.sceneID, record: f.record,
                    modelContext: f.application.modelContainer.mainContext, sceneID: f.sceneID,
                    validate: {}, retire: { {} })
            }
            #expect(f.lifetime.admits(owner: f.owner, sourceID: f.sceneID))
            #expect(!f.lifetime.admits(owner: other, sourceID: f.sceneID))
            #expect(f.owner.session == nil && other.session == nil)
            f.source.current = false
            #expect(throws: HanlinHostError.staleContext) { try f.lifetime.validateMountedSource() }
        }
    }

    @Test
    func cancellationDoesNotReportDrainBeforeTheOriginalTaskActuallyFinishes() async throws {
        try await withApp { f in
            try f.bind()
            let entered = Signal(), release = Signal()
            defer { release.fire() }
            let id = UUID()
            var completed = false
            let original = Task { @MainActor in
                await HanlinConversationLifetime.withOriginalExecution(lifetime: f.lifetime) {
                    defer { f.lifetime.originalTaskFinished(id) }
                    entered.fire()
                    await release.wait() // Deliberately remains alive after cancel.
                    completed = true
                }
            }
            try f.lifetime.retainOriginalTask(original, id: id, owner: f.owner, sourceID: f.sceneID)
            await entered.wait()
            f.lifetime.invalidate()
            #expect(original.isCancelled && !completed)
            var returned = false
            let joining = Task { @MainActor in
                try await f.lifetime.invalidateAndDrain()
                returned = true
            }
            await Task.yield()
            #expect(!returned && !completed)
            release.fire()
            try await joining.value
            #expect(returned && completed)
            try await f.lifetime.invalidateAndDrain()
        }
    }

    @Test
    func reentrantOriginalTaskClosesAdmissionWithoutCachingASelfJoinFailure() async throws {
        try await withApp { f in
            var joined = 0
            try f.bind(retire: { { joined += 1 } })
            let id = UUID()
            var refused = false
            let original = Task { @MainActor in
                await HanlinConversationLifetime.withOriginalExecution(lifetime: f.lifetime) {
                    defer { f.lifetime.originalTaskFinished(id) }
                    do {
                        try await f.lifetime.invalidateAndDrain()
                        Issue.record("An original task attempted to join itself")
                    } catch { refused = error as? HanlinHostError == .unresolvedWrite }
                }
            }
            try f.lifetime.retainOriginalTask(original, id: id, owner: f.owner, sourceID: f.sceneID)
            await original.value
            #expect(refused && f.lifetime.isInvalidated && joined == 0)
            try await f.lifetime.invalidateAndDrain()
            try await f.lifetime.invalidateAndDrain()
            #expect(joined == 1)
        }
    }

    @Test
    func unboundDraftObserverJoinsBothActualEntriesOfTheSameActivation() async throws {
        try await withApp { f in
            let activation = UUID()
            f.lifetime.observeDraftTask(.entered(activationID: activation))
            f.lifetime.observeDraftTask(.entered(activationID: activation))
            var remainingEntries = 2
            defer {
                for _ in 0..<remainingEntries { f.lifetime.observeDraftTask(.finished(activationID: activation)) }
            }
            var returned = false
            let joining = Task { @MainActor in
                try await f.lifetime.invalidateAndDrain()
                returned = true
            }
            await Task.yield()
            f.lifetime.observeDraftTask(.finished(activationID: activation))
            remainingEntries -= 1
            await Task.yield()
            #expect(!returned && !f.lifetime.isBound)
            f.lifetime.observeDraftTask(.finished(activationID: activation))
            remainingEntries -= 1
            try await joining.value
            #expect(returned)
        }
    }

    @Test
    func rejectedLateRegistrationCancelsItsExactTaskAndCannotReuseCachedSuccess() async throws {
        try await withApp { f in
            try f.bind()
            try await f.lifetime.invalidateAndDrain()
            var admitted = false
            let late = Task { @MainActor in
                guard !Task.isCancelled else { return }
                admitted = true
            }
            #expect(throws: HanlinHostError.staleContext) {
                try f.lifetime.retainOriginalTask(late, id: UUID(), owner: f.owner, sourceID: f.sceneID)
            }
            await late.value
            #expect(late.isCancelled && !admitted)
            do {
                try await f.lifetime.invalidateAndDrain()
                Issue.record("A rejected late task reused a cached successful boundary")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
        }
    }

    @Test
    func terminalBoundaryJoinsAnExistingOperationAndPreservesItsCompletedReceipt() async throws {
        try await withApp { f in
            try f.bind()
            let entered = Signal(), release = Signal()
            defer { release.fire() }
            let original = Task { @MainActor in
                try await HanlinConversationLifetime.withOriginalOperation(lifetime: f.lifetime) {
                    entered.fire()
                    await release.wait()
                    return "original completed effect receipt"
                }
            }
            await entered.wait()
            f.lifetime.invalidate()
            var returned = false
            let joining = Task { @MainActor in
                try await f.lifetime.invalidateAndDrain()
                returned = true
            }
            await Task.yield()
            #expect(!returned)
            release.fire()
            #expect(try await original.value == "original completed effect receipt")
            try await joining.value
            #expect(returned)
            var lateBodyRan = false
            do {
                try await HanlinConversationLifetime.withOriginalOperation(lifetime: f.lifetime) {
                    lateBodyRan = true
                }
                Issue.record("A retired source admitted a new async body")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(!lateBodyRan)
        }
    }

    @Test
    func capturedRequestRevokersRunOnceAndAllRealDrainsFinishAfterFailure() async throws {
        try await withApp { f in
            try f.bind()
            let firstID = UUID(), secondID = UUID()
            var revoked = Set<UUID>(), drained = Set<UUID>()
            try f.lifetime.retainOriginalRetirement(id: firstID, revoke: {
                revoked.insert(firstID)
                return {
                    drained.insert(firstID)
                    throw HanlinHostError.unresolvedWrite
                }
            })
            try f.lifetime.retainOriginalRetirement(id: secondID, revoke: {
                revoked.insert(secondID)
                return { drained.insert(secondID) }
            })
            f.lifetime.invalidate()
            #expect(revoked == [firstID, secondID] && drained.isEmpty)
            for _ in 0..<2 {
                do {
                    try await f.lifetime.invalidateAndDrain()
                    Issue.record("An original request retirement failure was lost")
                } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
            }
            #expect(revoked == [firstID, secondID] && drained == [firstID, secondID])
        }
    }

    @Test
    func realConversationViewBindsTheDisplayedOwnerAndTerminallyClosesItsCallbacks() async throws {
        try await withApp { f in
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive })
            let previous = scene.windows.first { $0.isKeyWindow }
            let window = UIWindow(windowScene: scene)
            window.frame = scene.coordinateSpace.bounds
            let host = UIHostingController(rootView: HanlinConversationView(lifetime: f.lifetime))
            window.rootViewController = host
            host.loadViewIfNeeded()
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            defer {
                window.isHidden = true
                window.rootViewController = nil
                previous?.makeKey()
            }
            let deadline = Date().addingTimeInterval(10)
            while !f.lifetime.isBound, Date() < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(f.lifetime.isBound && host.view.window === window && window.isKeyWindow)
            try f.lifetime.validateMountedSource()
            // A supplied standalone owner is NOT the actual ChatView @State owner.
            #expect(!f.lifetime.admits(owner: f.owner, sourceID: f.sceneID))
            f.lifetime.invalidate()
            #expect(throws: HanlinHostError.staleContext) { try f.lifetime.validateMountedSource() }
            try await f.lifetime.invalidateAndDrain()
            try await f.lifetime.invalidateAndDrain()
        }
    }
}

@MainActor
@Suite("Original rich snapshot terminal cutover", .serialized)
struct HanlinConversationTerminalSnapshotTests {
    @MainActor private final class Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinTerminal-" + UUID().uuidString)
        let authority = HanlinApplicationLegacyWriteAuthority()
        let configuration: HanlinApplicationConfiguration
        let container: ModelContainer
        let context: ModelContext
        let record: ChatRecords
        let message: ChatMessages
        let presentation: HanlinAppRichPresentation
        let hostContext: HanlinHostContext
        let access: HanlinSharedConversationAccess
        let store: HanlinSQLiteConversationStore
        let draft = HanlinComposerDraft(text: "Original draft")

        init() throws {
            configuration = .init(appIdentifier: "terminal-original-fixture", accountIdentifier: "fixture",
                workspaceIdentifier: "fixture", storage: .inMemory, legacyWriteAuthority: authority)
            container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            context = container.mainContext
            context.autosaveEnabled = false
            record = ChatRecords(id: UUID(), name: "Original terminal", type: "chat")
            record.input = draft.text
            message = ChatMessages(role: "assistant", text: "Original answer", record: record)
            context.insert(record); context.insert(message)
            record.messages = [message]
            try context.save()
            let namespace = try configuration.namespace(conversationID: #require(record.id), temporary: false)
            hostContext = .init(namespace: namespace, sceneID: UUID(), generation: UUID())
            access = try .init(verifiedContext: hostContext, isTemporary: false, isPrivate: false)
            store = try .init(directory: directory, access: access)
            presentation = .init(legacyWriteAuthority: authority)
        }

        var origin: ChatTurnStateOperations.MutationOrigin {
            .init(record: record, context: context, temporary: false,
                sceneID: hostContext.sceneID, suppliedSceneID: hostContext.sceneID)
        }

        func admit() async throws {
            _ = try await authority.admitLegacyWrite(for: #require(record.id), sceneID: hostContext.sceneID,
                configuration: configuration, modelContext: context, store: store, access: access) {}
        }

        func state() throws -> MessageOpenUIStateStore {
            try #require(presentation.state(for: message, conversation: record,
                conversationID: #require(record.id), context: context, temporary: false))
        }

        func durableBytes() throws -> Data? {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let id = message.id
            let rows = try reader.fetch(FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == id }))
            let saved = try #require(rows.count == 1 ? rows.first : nil)
            return withExtendedLifetime(reader) { saved.presentationSnapshotData }
        }
    }

    private func withFixture(_ operation: (Fixture) async throws -> Void) async throws {
        let f = try Fixture()
        defer {
            f.authority.invalidate()
            try? FileManager.default.removeItem(at: f.directory)
        }
        do { try await operation(f) }
        catch {
            let original = error
            try? await f.presentation.drainSnapshotWrites()
            throw original
        }
        try? await f.presentation.drainSnapshotWrites()
    }

    @Test
    func terminalSnapshotCannotBeReplacedByALateRetainedStoreOrCallback() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            state.set(.string("admitted שלום"), for: "field")
            let oldCallback = state.onChange
            f.presentation.retireSnapshotCallbacks()
            state.set(.string("late unadmitted"), for: "field")
            oldCallback?(state.snapshot)
            f.presentation.retireSnapshotCallbacks()
            try await f.presentation.drainSnapshotWrites()
            let bytes = try #require(try f.durableBytes())
            let saved = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
            #expect(saved.values["field"] == .string("admitted שלום"))
            #expect(!f.presentation.hasPendingSnapshotWrites && !f.context.hasChanges)
            let originalAssignment = f.record.presentationAssignmentData
            f.presentation.select("hanlin.research", conversation: f.record,
                conversationID: try #require(f.record.id), context: f.context, temporary: false)
            #expect(f.record.presentationAssignmentData == originalAssignment)
            #expect(f.presentation.state(for: f.message, conversation: f.record,
                conversationID: try #require(f.record.id), context: f.context, temporary: false) == nil)
            state.set(.string("later"), for: "field")
            oldCallback?(state.snapshot)
            #expect(!f.presentation.hasPendingSnapshotWrites && (try f.durableBytes()) == bytes)
        }
    }

    @Test
    func originalFinalWriterCommitsMessageOnlyInitializationWithoutANewPermit() async throws {
        try await withFixture { f in
            try await f.admit()
            let writer = HanlinDraftPersistence.CapturedWriter(draft: f.draft, record: f.record,
                context: f.context, origin: f.origin,
                scope: f.authority.capturedScope(for: f.record, in: f.context))
            try writer.resume(draft: f.draft, record: f.record, context: f.context,
                origin: f.origin, sceneAdmitted: true)
            _ = try f.state() // Original initialization deliberately remains save:false.
            writer.pause()
            f.presentation.retireSnapshotCallbacks()
            try await f.presentation.drainSnapshotWrites()
            let bytes = try #require(f.message.presentationSnapshotData)
            #expect(try f.durableBytes() == nil)
            #expect(!f.context.changedModelsArray.contains { $0 === f.record })
            _ = try writer.flushLatest(draft: f.draft, record: f.record, context: f.context,
                origin: f.origin, sceneAdmitted: true, temporary: false)
            #expect(try f.durableBytes() == nil) // Existing no-op is NOT a durable queue commit.
            _ = try writer.flushLatest(draft: f.draft, record: f.record, context: f.context,
                origin: f.origin, sceneAdmitted: true, temporary: false,
                commitPendingConversationChanges: true)
            #expect(try f.durableBytes() == bytes)
            #expect(!f.context.hasChanges && writer.failure == nil)
            writer.retire()
        }
    }

    @Test
    func replacedAuthorityCannotBeRefreshedByTerminalSnapshotRetirement() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            state.set(.string("queued"), for: "field")
            f.presentation.retireSnapshotCallbacks()
            try await f.admit() // Original per-conversation replacement leaves the queued writer on its OLD permit.
            for _ in 0..<2 {
                do {
                    try await f.presentation.drainSnapshotWrites()
                    Issue.record("Retirement refreshed an expired original snapshot permit")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
            }
            #expect(try f.durableBytes() == nil)
            #expect(!f.presentation.hasPendingSnapshotWrites)
        }
    }

    @Test
    func capturedSnapshotJoinDoesNotAdoptASuccessorWriteFailure() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            state.set(.string("original"), for: "field")
            let originalJoin = f.presentation.captureSnapshotWritesForDrain()
            try await originalJoin()
            let originalBytes = try #require(try f.durableBytes())
            #expect(!f.presentation.hasPendingSnapshotWrites)

            f.authority.invalidate()
            state.set(.string("unadmitted successor"), for: "field")
            do {
                try await f.presentation.drainSnapshotWrites()
                Issue.record("A successor write reused an expired original permit")
            } catch { #expect(error as? HanlinHostError == .staleContext) }

            try await originalJoin()
            #expect(try f.durableBytes() == originalBytes)
        }
    }

    @Test
    func capturedSnapshotJoinRetainsTheOriginalFailureAfterAValidSuccessor() async throws {
        try await withFixture { f in
            try await f.admit()
            let state = try f.state()
            state.set(.string("old queued"), for: "field")
            let originalJoin = f.presentation.captureSnapshotWritesForDrain()
            try await f.admit() // The original per-conversation binding replaces the queued permit.
            do {
                try await originalJoin()
                Issue.record("A captured old writer reported a successful revoked write")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(!f.presentation.hasPendingSnapshotWrites)

            state.set(.string("new admitted"), for: "field")
            // The original global first failure remains sticky by design.
            try? await f.presentation.drainSnapshotWrites()
            let bytes = try #require(try f.durableBytes())
            let saved = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
            #expect(saved.values["field"] == .string("new admitted"))
            do {
                try await originalJoin()
                Issue.record("A later successful writer erased the captured old failure")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
        }
    }

    @Test
    func exactMessageSnapshotJoinDoesNotAdoptAPredecessorsStickyFailure() async throws {
        try await withFixture { f in
            try await f.admit()
            let oldState = try f.state()
            oldState.set(.string("revoked original"), for: "field")
            let oldJoin = f.presentation.captureSnapshotWritesForDrain(for: f.message, conversation: f.record)
            try await f.admit() // The original per-conversation binding replaces the queued permit.
            do {
                try await oldJoin()
                Issue.record("The captured original writer ignored its revoked permit")
            } catch { #expect(error as? HanlinHostError == .staleContext) }

            let successor = ChatMessages(role: "assistant", text: "Successor answer", record: f.record)
            f.context.insert(successor)
            f.record.messages = [f.message, successor]
            try f.context.save()
            let state = try #require(f.presentation.state(for: successor, conversation: f.record,
                conversationID: #require(f.record.id), context: f.context, temporary: false))
            state.set(.string("new admitted"), for: "field")
            let successorJoin = f.presentation.captureSnapshotWritesForDrain(for: successor, conversation: f.record)
            try await successorJoin()
            let bytes = try #require(successor.presentationSnapshotData)
            let snapshot = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
            #expect(snapshot.values["field"] == .string("new admitted") && !f.context.hasChanges)
            do {
                try await oldJoin()
                Issue.record("The predecessor's original failure was lost")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            do {
                try await f.presentation.drainSnapshotWrites()
                Issue.record("The existing global failure policy was changed")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            try await successorJoin()
        }
    }
}
