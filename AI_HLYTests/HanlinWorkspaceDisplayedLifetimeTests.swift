import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

/// These cases use the original registered application, issued access handle,
/// ToolResultStore and FileService. They do not start a model or replacement Session.
@MainActor
@Suite("Original workspace follows the displayed conversation lifetime", .serialized)
struct HanlinWorkspaceDisplayedLifetimeTests {
    @MainActor private final class Source { var current = true }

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

    @MainActor private final class PullGate {
        let entered = Signal(), release = Signal()
        var validations = 0
        var reentrantDrainRejected = false
        func validate(_ lifetime: HanlinConversationLifetime, retiring: Bool) async throws {
            validations += 1
            if validations == 3 {
                // The first original chunk completed both authority checks.
                // This is the actual second pull's pre-read authority callback.
                if retiring {
                    do {
                        try await lifetime.invalidateAndDrain()
                        Issue.record("A direct original pull was allowed to drain itself")
                    } catch {
                        reentrantDrainRejected = error as? HanlinHostError == .unresolvedWrite
                    }
                }
                entered.fire()
                await release.wait()
            }
            try lifetime.validateMountedSource()
        }
    }

    @MainActor private final class Fixture {
        let application: HanlinApplicationContext
        let record: ChatRecords
        let owner = HanlinAppAgentSessionOwner()
        let sceneID = UUID()
        let source = Source()
        let context: HanlinHostCallContext
        let store: ToolResultStore
        var lifetime: HanlinConversationLifetime?
        var authorityCurrent = true
        var onResolve: (@MainActor () throws -> Void)?

        init(bound: Bool) throws {
            application = try #require(HanlinApplicationContextRegistry.soleContext())
            record = ChatRecords(id: UUID(), name: "Displayed workspace fixture", type: "chat")
            application.modelContainer.mainContext.insert(record)
            try application.modelContainer.mainContext.save()
            let id = try #require(record.id)
            let session = HanlinHostSession(conversationID: id, context: .init(
                namespace: try application.configuration.namespace(conversationID: id, temporary: false),
                sceneID: sceneID, generation: UUID()))
            context = .forAgent(session: session, profileID: nil, temporary: false)
            store = ToolResultStore(workspace: try #require(context.agentWorkspace))
            lifetime = try newLifetime()
            if bound { try bind() }
        }

        func newLifetime() throws -> HanlinConversationLifetime {
            try .init(context: application, conversationID: #require(record.id),
                executionSceneID: sceneID, validateSource: { [source] in
                    guard source.current else { throw HanlinHostError.staleContext }
                })
        }

        func bind() throws {
            let lifetime = try #require(lifetime)
            try lifetime.bind(owner: owner, sourceID: sceneID, record: record,
                modelContext: application.modelContainer.mainContext, sceneID: sceneID,
                validate: { [source] in
                    guard source.current else { throw HanlinHostError.staleContext }
                }, retire: { {} })
        }

        func issued(_ lifetime: HanlinConversationLifetime?) throws -> HanlinAgentWorkspaceAccess {
            try .init(context: context, store: store, lifetime: lifetime) { [weak self] in
                guard let self, self.authorityCurrent else { throw HanlinHostError.staleContext }
                try self.onResolve?()
                return self.context
            }
        }

        func entry() throws -> HanlinWorkspaceRunEntry {
            let id = try #require(record.id)
            return .init(rootConversationID: id, conversationTitle: "Original target",
                run: .init(id: UUID(), conversationID: id, profileID: nil,
                    profileName: nil, rowID: nil, isDelegated: false), temporary: false)
        }

        func retireWhenPublished(root: URL, leaf: String) {
            onResolve = { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                if let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
                    for case let url as URL in files where url.lastPathComponent == leaf {
                        if FileManager.default.fileExists(atPath: url.path) {
                            self.onResolve = nil
                            self.lifetime?.invalidate()
                            throw HanlinHostError.staleContext
                        }
                    }
                }
            }
        }

        func close() async {
            onResolve = nil
            try? await lifetime?.invalidateAndDrain()
            application.modelContainer.mainContext.delete(record)
            try? application.modelContainer.mainContext.save()
            try? FileManager.default.removeItem(at: store.directory)
        }
    }

    private func withFixture(bound: Bool = true,
                             _ operation: (Fixture) async throws -> Void) async throws {
        let fixture = try Fixture(bound: bound)
        do { try await operation(fixture) }
        catch {
            let original = error
            await fixture.close()
            throw original
        }
        await fixture.close()
    }

    @Test
    func liveOwnerIssuanceRequiresTheMountedOriginalSourceAndOwner() async throws {
        try await withFixture(bound: false) { f in
            #expect(throws: HanlinHostError.staleContext) { _ = try f.issued(f.lifetime) }
            try f.bind()
            let lifetime = try #require(f.lifetime)
            let access = try f.issued(lifetime)
            let binding = HanlinWorkspaceLifetimeBinding(lifetime)
            #expect(try binding.requireCurrent(application: f.application,
                conversationID: f.record.id, owner: f.owner) === lifetime)
            #expect(throws: HanlinHostError.staleContext) {
                _ = try binding.requireCurrent(conversationID: UUID())
            }
            let otherOwner = HanlinAppAgentSessionOwner()
            #expect(throws: HanlinHostError.staleContext) {
                _ = try otherOwner.agentWorkspace(conversation: f.record,
                    conversationID: #require(f.record.id), modelContext: f.application.modelContainer.mainContext,
                    temporary: false, runID: UUID(), lifetime: lifetime)
            }
            #expect(f.owner.session == nil && otherOwner.session == nil)
            f.source.current = false
            #expect(throws: HanlinHostError.staleContext) { _ = try access.artifacts() }
            // An omitted lifetime preserves the existing independent access contract.
            #expect(try f.issued(nil).artifacts().isEmpty)
        }
    }

    @Test
    func releasedSuppliedLifetimeCannotBecomeLegacyOrAdoptAReplacement() async throws {
        try await withFixture { f in
            let issued = try f.issued(f.lifetime)
            let center = HanlinWorkspaceArtifactCenter(handle: issued)
            weak var released = f.lifetime
            f.lifetime = nil
            #expect(released == nil)
            #expect(throws: HanlinHostError.staleContext) { _ = try issued.artifacts() }
            #expect(throws: HanlinHostError.staleContext) { try center.reissue(f.issued(nil)) }
            f.lifetime = try f.newLifetime()
            try f.bind()
            #expect(throws: HanlinHostError.staleContext) { try center.reissue(f.issued(f.lifetime)) }
            #expect(center.handle === issued)
            #expect(try f.issued(f.lifetime).artifacts().isEmpty)
        }
    }

    @Test
    func refreshKeepsTheSameLifetimeAndCannotDowngradeToAnUnboundHandle() async throws {
        try await withFixture { f in
            let entry = try f.entry()
            var current = try f.issued(f.lifetime)
            var openings = 0
            let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {},
                discoveringEntries: { ([entry], []) }, openingEntry: { _ in
                    openings += 1
                    return current
                }, recordedRun: .init(rootConversationID: entry.rootConversationID, runID: entry.run.id),
                lifetime: f.lifetime)
            browser.refresh()
            let center = try #require(browser.shelves.first?.center)
            let first = current
            current = try f.issued(nil)
            browser.refresh()
            #expect(browser.shelves.isEmpty && !browser.warnings.isEmpty && center.handle === first)
            current = try f.issued(f.lifetime)
            browser.refresh()
            #expect(browser.shelves.first?.center === center && center.handle === current)
            let before = openings
            f.lifetime?.invalidate()
            browser.refresh()
            #expect(openings == before && browser.entries.isEmpty && browser.shelves.isEmpty)
            #expect(throws: HanlinHostError.staleContext) { _ = try browser.open(entry) }
        }
    }

    @Test
    func recordedTargetRetainsItsOwnAuthorityAlongsideADifferentDisplayedRoot() async throws {
        try await withFixture { root in
            try await withFixture { target in
                #expect(root.record.id != target.record.id && root.application === target.application)
                let handle = try target.issued(root.lifetime)
                let entry = try target.entry()
                let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {},
                    discoveringEntries: { ([entry], []) }, openingEntry: { _ in handle },
                    recordedRun: .init(rootConversationID: entry.rootConversationID, runID: entry.run.id),
                    lifetime: root.lifetime)
                browser.refresh()
                let center = try #require(browser.shelves.first?.center)
                let bytes = Data("original independent target".utf8)
                try await center.create(bytes, title: "Target", mimeType: "text/plain",
                    versionOf: nil, expectedLatestVersion: nil, retention: .durable)
                let artifact = try #require(center.lastCreated)
                #expect(handle.identity.isSameWorkspace(as: try #require(target.context.agentWorkspace)))
                #expect(!handle.identity.isSameWorkspace(as: try #require(root.context.agentWorkspace)))
                target.authorityCurrent = false
                #expect(throws: HanlinHostError.staleContext) { _ = try handle.artifacts() }
                target.authorityCurrent = true
                root.lifetime?.invalidate()
                #expect(throws: HanlinHostError.staleContext) { _ = try handle.artifacts() }
                #expect(target.store.fullPayload(for: artifact.referenceID) == String(decoding: bytes, as: UTF8.self))
                #expect(try target.issued(nil).artifacts().count == 1)
            }
        }
    }

    @Test(arguments: ["import", "export", "restore"])
    func publishedFileReceiptSurvivesDisplayedRetirementAndRefresh(operation: String) async throws {
        try await withFixture { f in
            let entry = try f.entry()
            let handle = try f.issued(f.lifetime)
            let browser = HanlinWorkspaceBrowserCenter(validatingApplication: {},
                discoveringEntries: { ([entry], []) }, openingEntry: { _ in handle }, lifetime: f.lifetime)
            browser.refresh()
            let center = try #require(browser.shelves.first?.center)
            let bytes = Data("actual retained bytes שלום".utf8)
            try await center.create(bytes, title: "Original", mimeType: "text/plain",
                versionOf: nil, expectedLatestVersion: nil, retention: .durable)
            let original = try #require(center.lastCreated)
            let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            defer { try? FileManager.default.removeItem(at: source) }
            try bytes.write(to: source)
            let leaf = operation == "restore" ? HanlinWorkspaceArtifactPresentation.suggestedFileName(original)
                : operation == "import" ? source.lastPathComponent : "published.txt"
            let root = try await HanlinFileService.physicalURL(for: "AgentArtifacts", area: .documents,
                scope: .agent, context: f.context)
            f.retireWhenPublished(root: root, leaf: leaf)
            let receipt: HanlinAgentArtifactFileReceipt
            switch operation {
            case "import":
                let selected = try await HanlinWorkspaceImportedFile.metadata(source)
                receipt = try await center.importFile(selected,
                    title: "Imported", mimeType: "text/plain", versionOf: nil,
                    expectedLatestVersion: nil, retention: .durable)
            case "export":
                receipt = try await center.export(original, fileName: leaf)
            default:
                receipt = try await center.restore(original, expectedLatestVersion: 1)
            }
            let url = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
                area: .documents, scope: .agent, context: f.context)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            try await f.lifetime?.invalidateAndDrain()
            browser.refresh()
            #expect(f.lifetime?.isInvalidated == true && browser.shelves.isEmpty)
            #expect(receipt.artifact == nil && receipt.registrationError != nil)
            #expect(browser.publicationWarnings.map(\.receipt) == [receipt])
            #expect(browser.publicationWarnings.allSatisfy { $0.handle == nil })
            #expect(center.pendingExports.isEmpty && center.pendingRestores.isEmpty)
            #expect(center.imports.count + center.exports.count + center.restores.count == 1)
            #expect(try Data(contentsOf: url) == bytes)
            #expect(try f.store.artifacts().count == 1)
            #expect(throws: HanlinHostError.staleContext) { try center.reissue(f.issued(nil)) }
            #expect(browser.publicationWarnings.map(\.receipt) == [receipt])
        }
    }

    @Test
    func directWireKeepsTheCommittedReceiptWhenLaterRegistrationIsRetired() async throws {
        try await withFixture { f in
            let handle = try f.issued(f.lifetime)
            let original = try await handle.create(Data("wire publication".utf8), title: "Wire", mimeType: "text/plain")
            let root = try await HanlinFileService.physicalURL(for: "AgentArtifacts", area: .documents,
                scope: .agent, context: f.context)
            f.retireWhenPublished(root: root, leaf: "wire.txt")
            var command = HanlinAgentWorkspaceCommand(operation: .export)
            command.reference = original.referenceID; command.fileName = "wire.txt"
            let payload = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
            let response = try await handle.invokeWorkspace(payloadJSON: payload)
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            let result = try decoder.decode(HanlinAgentWorkspaceResponse.self, from: Data(response.utf8))
            #expect(result.effectState == .confirmedCommitted && !result.authorityCurrent)
            let receipt = try decoder.decode(HanlinAgentArtifactExport.self,
                from: result.result.canonicalJSONData(limits: .unbounded))
            let url = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
                area: .documents, scope: .agent, context: f.context)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            try await f.lifetime?.invalidateAndDrain()
            #expect(receipt.artifact == nil && receipt.registrationError != nil)
            #expect(try Data(contentsOf: url) == Data("wire publication".utf8))
            #expect(try f.store.artifacts().count == 1)
        }
    }

    @Test
    func directPullRetirementJoinsTheOriginalFileReaderBeforeCompleting() async throws {
        try await withFixture(bound: false) { f in
            let lifetime = try #require(f.lifetime)
            let terminalEntered = Signal()
            try lifetime.bind(owner: f.owner, sourceID: f.sceneID, record: f.record,
                modelContext: f.application.modelContainer.mainContext, sceneID: f.sceneID,
                validate: { [source = f.source] in
                    guard source.current else { throw HanlinHostError.staleContext }
                }, retire: { { terminalEntered.fire() } })
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bin")
            defer { try? FileManager.default.removeItem(at: url) }
            let bytes = Data("abcdef".utf8)
            try bytes.write(to: url)
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let gate = PullGate()
            let original = try HanlinFileService.readStream(handle: handle, byteCount: bytes.count,
                chunkSize: 2, validateAuthority: { try await gate.validate(lifetime, retiring: true) })
            let stream = try HanlinWorkspaceLifetimeStream.following(original,
                lifetime: HanlinWorkspaceLifetimeBinding(lifetime))
            let pull = Task { @MainActor in
                var iterator = stream.makeAsyncIterator()
                let first = try await iterator.next(isolation: MainActor.shared)
                #expect(first == Data(bytes.prefix(2)))
                return try await iterator.next(isolation: MainActor.shared)
            }
            defer { gate.release.fire(); pull.cancel() }
            await gate.entered.wait()
            #expect(gate.validations == 3 && gate.reentrantDrainRejected && lifetime.isInvalidated)
            #expect(try handle.offset() == 2)
            var drained = false
            let joining = Task { @MainActor in
                try await lifetime.invalidateAndDrain()
                drained = true
            }
            await terminalEntered.wait()
            await Task.yield()
            #expect(!drained)
            gate.release.fire()
            do {
                _ = try await pull.value
                Issue.record("An original read returned bytes after source retirement")
            } catch HanlinHostError.staleContext {}
            try await joining.value
            #expect(drained && gate.validations == 3)
            var readAfterCloseWasRefused = false
            do { _ = try handle.read(upToCount: 1) }
            catch { readAfterCloseWasRefused = true }
            #expect(readAfterCloseWasRefused)
            #expect(try Data(contentsOf: url) == bytes)
        }
    }

    @Test
    func directPullCancellationKeepsTheOriginalReaderCancellationAndClosesItsHandle() async throws {
        try await withFixture { f in
            let lifetime = try #require(f.lifetime)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bin")
            defer { try? FileManager.default.removeItem(at: url) }
            let bytes = Data("abcdef".utf8)
            try bytes.write(to: url)
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let gate = PullGate()
            let original = try HanlinFileService.readStream(handle: handle, byteCount: bytes.count,
                chunkSize: 2, validateAuthority: { try await gate.validate(lifetime, retiring: false) })
            let stream = try HanlinWorkspaceLifetimeStream.following(original,
                lifetime: HanlinWorkspaceLifetimeBinding(lifetime))
            let pull = Task { @MainActor in
                var iterator = stream.makeAsyncIterator()
                let first = try await iterator.next(isolation: MainActor.shared)
                #expect(first == Data(bytes.prefix(2)))
                return try await iterator.next(isolation: MainActor.shared)
            }
            defer { gate.release.fire(); pull.cancel() }
            await gate.entered.wait()
            #expect(gate.validations == 3 && !lifetime.isInvalidated)
            pull.cancel()
            gate.release.fire()
            do {
                _ = try await pull.value
                Issue.record("The original reader did not report cancellation")
            } catch is CancellationError {}
            try await lifetime.drainOriginalOperations()
            #expect(!lifetime.isInvalidated && gate.validations == 3)
            var readAfterCloseWasRefused = false
            do { _ = try handle.read(upToCount: 1) }
            catch { readAfterCloseWasRefused = true }
            #expect(readAfterCloseWasRefused)
            #expect(try Data(contentsOf: url) == bytes)
        }
    }

    @Test(arguments: ["retired", "released"])
    func issuedStreamKeepsSerialBytesAndNeverDowngradesItsSuppliedLifetime(reason: String) async throws {
        try await withFixture { f in
            let access = try f.issued(f.lifetime)
            let bytes = Data("original serial bytes".utf8)
            let artifact = try await access.create(bytes, title: "Original stream", mimeType: "text/plain")
            let stream = try await access.stream(reference: artifact.referenceID, chunkSize: 3)
            var iterator = stream.makeAsyncIterator()
            let first = try await iterator.next(isolation: MainActor.shared)
            let second = try await iterator.next(isolation: MainActor.shared)
            #expect(first == Data(bytes.prefix(3)) && second == Data(bytes.dropFirst(3).prefix(3)))
            weak var supplied = f.lifetime
            if reason == "retired" { f.lifetime?.invalidate() }
            else {
                f.lifetime = nil
                #expect(supplied == nil)
            }
            do {
                _ = try await iterator.next(isolation: MainActor.shared)
                Issue.record("A retired or released source supplied a later chunk")
            } catch HanlinHostError.staleContext {}
            // A separate legacy handle still uses its original stream and authority.
            let legacy = try f.issued(nil)
            let legacyStream = try await legacy.stream(reference: artifact.referenceID, chunkSize: 3)
            var collected = Data()
            for try await chunk in legacyStream { collected.append(chunk) }
            #expect(collected == bytes)
            #expect(f.store.fullPayload(for: artifact.referenceID) == String(decoding: bytes, as: UTF8.self))
        }
    }
}
