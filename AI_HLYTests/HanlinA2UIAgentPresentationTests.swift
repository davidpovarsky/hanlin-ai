#if HANLIN_A2UI_POC
import A2UICore
import AISDKProvider
import BasicCatalogSwiftUI
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import Testing
#if canImport(UIKit)
import HanlinChatUI
import SwiftUI
import UIKit
#endif
@testable import AI_Hanlin

private struct PresentationModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "structured"
    let parts: [LanguageModelV3StreamPart]
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        .init(stream: AsyncThrowingStream { output in
            for part in parts { output.yield(part) }
            output.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            output.finish()
        })
    }
}

/// Test-only host. It authorizes one input shape and performs no native business effects.
private actor PresentationHost: HanlinHostIntegration, HanlinHostInteractionSource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    let captured: HanlinHostContext
    private(set) var prepared = 0
    init(_ context: HanlinHostContext) { captured = context }
    func context(for session: HanlinHostSession) async -> HanlinHostContext { captured }
    func catalog(for context: HanlinHostContext) async -> HanlinHostCatalog {
        .init(revision: .init(1), context: context, tools: [])
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        throw HanlinHostError.denied
    }
    func cancel(_ invocation: HanlinToolInvocationID) async {}
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult { throw HanlinHostError.denied }
    func prepareInteraction(_ request: HanlinHostInteractionRequest) async throws -> HanlinHostInteractionContinuation {
        guard request.origin.session.context == captured, request.actionID == "submit",
              case .object = request.arguments else { throw HanlinHostError.denied }
        prepared += 1
        return .init(userMessage: "Synthetic form submission")
    }
}

@MainActor
private final class PresentationFixture {
    let messageID: UUID, surfacePartID: UUID
    let secondMessageID: UUID
    let host: PresentationHost
    let persistence: HanlinInMemoryConversationStore
    let session: HanlinAgentSession
    let adapter: HanlinA2UIAgentPresentationAdapter
    let completed: AsyncStream<HanlinAgentRunCompletion>
    let actions: AsyncStream<HanlinHostInteractionRequest>
    static let model = HanlinModelReference(provider: "fixture", modelID: "structured")

    init(malformed: Bool = false, duplicatePartIDAcrossMessages: Bool = false,
         additionalFrames: [String] = []) throws {
        let messageID = UUID(), surfacePartID = UUID()
        self.messageID = messageID; self.surfacePartID = surfacePartID
        let secondMessageID = UUID()
        self.secondMessageID = secondMessageID
        let persistence = HanlinInMemoryConversationStore()
        self.persistence = persistence
        let namespace = try HanlinConversationNamespace(app: "consumer-proof", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let host = PresentationHost(context)
        self.host = host
        let identity = HanlinHostSession(conversationID: UUID(), context: context)
        let url = try originalA2UIPresentationFixtureURL()
        let frames = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
        var canonical = [try HanlinChatStructuredPart(messageID: messageID, partID: UUID(), sequence: 0, payload: .textDelta("Before"))]
        for (index, frame) in frames.enumerated() {
            canonical.append(try .init(messageID: messageID, partID: surfacePartID, sequence: UInt64(index + 1),
                payload: .a2uiMessage(protocolVersion: "1.0", json: Data((malformed && index == 0 ? "{" : frame).utf8))))
        }
        canonical.append(try .init(messageID: messageID, partID: UUID(), sequence: 4, payload: .textDelta("After")))
        for (index, frame) in additionalFrames.enumerated() {
            canonical.append(try .init(messageID: messageID, partID: surfacePartID, sequence: UInt64(index + 5),
                payload: .a2uiMessage(protocolVersion: "1.0", json: Data(frame.utf8))))
        }
        if duplicatePartIDAcrossMessages {
            for (index, frame) in frames.enumerated() {
                canonical.append(try .init(messageID: secondMessageID, partID: surfacePartID, sequence: UInt64(index),
                    payload: .a2uiMessage(protocolVersion: "1.0", json: Data(frame.utf8))))
            }
        }
        let engine = HanlinAISDKAgentEngine(
            configuration: .init(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: ""),
            model: .v3(PresentationModel(parts: try canonical.map { .custom(try $0.providerContent()) })),
            descriptor: .init(kind: .openAICompatible, modelID: "structured", baseURL: URL(filePath: "/fixture"),
                              structuredPartChannel: HanlinChatStructuredPart.channel))
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: persistence)
        self.session = session
        let completionPair = AsyncStream<HanlinAgentRunCompletion>.makeStream()
        let actionPair = AsyncStream<HanlinHostInteractionRequest>.makeStream()
        completed = completionPair.stream; actions = actionPair.stream
        let consumer = HanlinA2UIAgentPresentationAdapter(session: session) { request, _ in actionPair.continuation.yield(request) }
        adapter = consumer
        session.onRunCompletion = { value in consumer.completed(value); completionPair.continuation.yield(value) }
        session.onSessionInvalidated = { consumer.invalidate($0) }
    }

    /// Intentionally waits for the producer callback BEFORE reading its buffered stream.
    func firstRun() async throws -> (UUID, [HanlinAgentEvent]) {
        let stream = try await session.stream(messages: [.init(role: .user, text: "Synthetic form")], modelReference: Self.model)
        var iterator = completed.makeAsyncIterator()
        let end = try #require(await iterator.next())
        var events: [HanlinAgentEvent] = []
        for try await event in stream { events.append(event); _ = try adapter.receive(event) }
        let content = try #require(adapter.source?.projection(runID: end.runID, messageID: messageID, text: "BeforeAfter"))
        #expect(content.parts.count == 3)
        #expect(adapter.producerStreamDrained(runID: end.runID))
        #expect(!adapter.producerStreamDrained(runID: end.runID))
        return (end.runID, events)
    }

    func projection(_ run: UUID) throws -> HanlinA2UIResultProjection {
        let message = try #require(adapter.source?.projection(runID: run, messageID: messageID, text: "BeforeAfter"))
        return try #require(message.surface(for: message.parts[1]))
    }

    func node(_ projection: HanlinA2UIResultProjection, id: String) throws -> Node {
        var pending = [try #require(projection.surface("form-a")?.rootNode)]
        while let item = pending.popLast() {
            if item.id == id { return item }
            pending.append(contentsOf: item.allChildNodes)
        }
        throw HanlinHostError.invalidRecord
    }
}

@Suite(.serialized) @MainActor
struct HanlinA2UIAgentPresentationTests {
    @Test(.timeLimit(.minutes(1)))
    func bufferedEOFRetainsRealRendererActionAndSeparateRunIdentity() async throws {
        let f = try PresentationFixture()
        let (run, events) = try await f.firstRun()
        let projection = try f.projection(run)
        #expect(projection.isReceivingFinished && !projection.isReadOnly)
        #expect(f.adapter.isCurrent(projection.key))
        #expect(projection.key.callID == nil)
        A2UITextField(node: try f.node(projection, id: "name")).valueBinding.wrappedValue = "After EOF"
        let action = try #require(try f.node(projection, id: "submit").action(for: "action", userActivation: true))
        action()
        var actions = f.actions.makeAsyncIterator()
        let request = try #require(await actions.next())
        #expect(request.origin == .init(session: f.session.identity, runID: run, messageID: f.messageID, partID: f.surfacePartID))
        let json = try JSONSerialization.jsonObject(with: request.arguments.canonicalJSONData()) as? [String: Any]
        #expect((json?["context"] as? [String: Any])?["name"] as? String == "After EOF")
        let next = try await f.session.continueInteraction(request, messages: [], modelReference: PresentationFixture.model)
        var newRun: UUID?
        for try await event in next {
            #expect(event.runID != run && event.interactionOrigin == request.origin)
            newRun = event.runID; _ = try f.adapter.receive(event)
        }
        let second = try #require(newRun)
        #expect(f.adapter.producerStreamDrained(runID: second))
        #expect(try f.projection(second).key != projection.key)
        #expect(try f.projection(run).key == projection.key)
        #expect(await f.host.prepared == 1)
        let old = try #require(events.first { if case .structuredPart = $0.event { return true }; return false })
        #expect(throws: HanlinA2UIAgentPresentationAdapter.AdmissionError.endedRun) { try f.adapter.receive(old) }
        await f.session.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func canonicalRecordReplayKeepsBytesAndCannotRestoreActions() async throws {
        let f = try PresentationFixture()
        let (run, _) = try await f.firstRun()
        let saved = try #require(await f.persistence.load(f.session.identity.conversationID, namespace: f.session.identity.context.namespace))
        let restored = try JSONDecoder().decode(HanlinConversationRecord.self, from: JSONEncoder().encode(saved))
        #expect(restored == saved)
        let engine = HanlinAISDKAgentEngine(configuration: .init(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: ""),
                                             model: .v3(PresentationModel(parts: [])))
        let reopened = HanlinAgentSession(identity: f.session.identity, host: f.host, engine: engine, store: f.persistence)
        let replay = HanlinA2UIAgentPresentationAdapter(session: reopened) { _, _ in Issue.record("Replay forwarded an action") }
        try replay.replay(restored, runID: run, messageID: f.messageID)
        try replay.replay(restored, runID: run, messageID: f.messageID)
        let message = try #require(replay.source?.projection(runID: run, messageID: f.messageID, text: "BeforeAfter"))
        let surface = try #require(message.surface(for: message.parts[1]))
        #expect(surface.isReadOnly && !replay.isCurrent(surface.key))
        let action = try f.node(surface, id: "submit").action(for: "action", userActivation: true)
        action?()
        let origin = HanlinHostInteractionOrigin(session: reopened.identity, runID: run, messageID: f.messageID, partID: f.surfacePartID)
        do {
            _ = try await reopened.continueInteraction(.init(origin: origin, actionID: "submit", arguments: .object([:])),
                messages: [], modelReference: PresentationFixture.model)
            Issue.record("Reopened record restored native authority")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(await f.host.prepared == 0)
        await reopened.invalidate()
        await f.session.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func invalidationRejectsQueuedOriginalEventsAndKeys() async throws {
        let f = try PresentationFixture()
        let (run, events) = try await f.firstRun()
        let projection = try f.projection(run)
        await f.session.invalidate()
        #expect(!f.adapter.isCurrent(projection.key) && projection.isClosed)
        let old = try #require(events.first)
        #expect(throws: HanlinA2UIAgentPresentationAdapter.AdmissionError.foreignSession) { try f.adapter.receive(old) }
        #expect(f.adapter.source?.projection(runID: run, messageID: f.messageID, text: "BeforeAfter")?.plainText == "BeforeAfter")
        #expect(await f.host.prepared == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func malformedCompletePartStaysUnavailableAndPreservesAdjacentText() async throws {
        let f = try PresentationFixture(malformed: true)
        let (run, _) = try await f.firstRun()
        let message = try #require(f.adapter.source?.projection(runID: run, messageID: f.messageID, text: "BeforeAfter"))
        guard case .unavailable = message.parts[1].content else { Issue.record("Malformed Surface revived"); return }
        #expect(message.surface(for: message.parts[1]) == nil)
        #expect(await f.host.prepared == 0)
        let saved = try #require(await f.persistence.load(f.session.identity.conversationID, namespace: f.session.identity.context.namespace))
        #expect(try saved.structuredEntries(runID: run, messageID: f.messageID).count == 5)
        await f.session.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func completedRunBudgetRevokesBeforeUnboundedIdentityGrowth() async throws {
        let f = try PresentationFixture()
        let (firstRun, _) = try await f.firstRun()
        let original = try f.projection(firstRun)
        // Producer completion alone must consume the budget too, even when a caller never
        // forwards structured events. Only actual Session callbacks can construct completions.
        for _ in 1..<65 {
            let stream = try await f.session.stream(messages: [.init(role: .user, text: "Synthetic budget control")],
                                                    modelReference: PresentationFixture.model)
            var done = f.completed.makeAsyncIterator()
            _ = try #require(await done.next())
            for try await _ in stream {}
        }
        #expect(original.isClosed && !f.adapter.isCurrent(original.key))
        #expect(f.adapter.source?.projection(runID: firstRun, messageID: f.messageID, text: "BeforeAfter")?.plainText == "BeforeAfter")
        #expect(await f.host.prepared == 0)
        await f.session.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func canonicalMessagesCanReusePartIDWithoutSharingFormState() async throws {
        let f = try PresentationFixture(duplicatePartIDAcrossMessages: true)
        let (run, _) = try await f.firstRun()
        let first = try f.projection(run)
        let secondMessage = try #require(f.adapter.source?.projection(runID: run, messageID: f.secondMessageID, text: ""))
        let second = try #require(secondMessage.surface(for: secondMessage.parts[0]))
        #expect(first.key.resultID == second.key.resultID && first.key.origin != second.key.origin)
        A2UITextField(node: try f.node(first, id: "name")).valueBinding.wrappedValue = "Only first message"
        #expect(try f.node(second, id: "greeting").string(for: "text") == "Ada")
        #expect(f.adapter.discard(first.key))
        #expect(first.isClosed && !second.isClosed && f.adapter.isCurrent(second.key))
        let oldOrigin = HanlinHostInteractionOrigin(session: f.session.identity, runID: run,
                                                   messageID: f.messageID, partID: f.surfacePartID)
        do {
            _ = try await f.session.continueInteraction(.init(origin: oldOrigin, actionID: "submit", arguments: .object([:])),
                messages: [], modelReference: PresentationFixture.model)
            Issue.record("Deleted exact message retained native admission")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(await f.host.prepared == 0)
        await f.session.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func acceptedDataUpdatesRetainSourceWithoutSuppressingStructuralOrFailurePublication() async throws {
        let frames = try publicationBoundaryFrames()
        try await withPublicationFixture(additionalFrames: frames) { f in
            let (run, events) = try await bufferedPublicationEvents(f)
            var structuredCount = 0
            var partIDs: [UUID]?
            var originalRoot: ObjectIdentifier?
            var live: HanlinA2UIResultProjection?
            for event in events {
                guard case .structuredPart(let part) = event.event else {
                    _ = try f.adapter.receive(event)
                    continue
                }
                structuredCount += 1
                let previous = f.adapter.source
                let accepted = try f.adapter.receive(event)
                let current = try #require(f.adapter.source)
                if part.sequence == 13 {
                    #expect(!accepted && current === previous)
                    continue
                }
                #expect(accepted)
                if [UInt64(2), 5, 10].contains(part.sequence) {
                    let previous = try #require(previous)
                    #expect(current === previous)
                } else {
                    #expect(current !== previous)
                }
                let message = try #require(current.registeredProjection(runID: run, messageID: f.messageID))
                if part.sequence >= 4 {
                    #expect(message.plainText == "BeforeAfter")
                    if let partIDs { #expect(message.parts.map(\.id) == partIDs) }
                    else { partIDs = message.parts.map(\.id) }
                }
                switch part.sequence {
                case 3:
                    let projection = try #require(message.surface(for: message.parts[1]))
                    live = projection
                    originalRoot = try #require(projection.surface("form-a")?.rootNode).identity
                    #expect(try f.node(projection, id: "greeting").string(for: "text") == "Ada")
                case 5:
                    let projection = try #require(live)
                    #expect(try f.node(projection, id: "greeting").string(for: "text") == "Grace")
                    #expect(projection.surface("form-a")?.rootNode?.identity == originalRoot)
                    #expect(try f.adapter.receive(event) == false)
                    #expect(f.adapter.source === current)
                case 6:
                    let projection = try #require(live)
                    // An updateComponents can retain the same root and still must publish.
                    #expect(projection.surface("form-a")?.rootNode?.identity == originalRoot)
                    #expect(try f.node(projection, id: "greeting").string(for: "text") == "Structural text")
                case 7:
                    #expect(try f.node(try #require(live), id: "greeting").string(for: "text") == "Grace")
                case 8:
                    #expect(live?.surface("form-a") == nil)
                case 9:
                    #expect(live?.surfaceIDs == ["form-b"])
                case 11:
                    #expect(live?.surface("form-b")?.rootNode?.string(for: "text") == "Another surface")
                case 12:
                    guard case .unavailable = message.parts[1].content else {
                        Issue.record("Original ingress rejection did not publish the unavailable part")
                        throw PublicationFixtureFailure.invalidState("multi-key rejection")
                    }
                    #expect(message.surface(for: message.parts[1]) == nil)
                    #expect(live?.isReadOnly == true)
                    if let live { #expect(!f.adapter.isCurrent(live.key)) }
                default: break
                }
            }
            #expect(structuredCount == 14)
            let beforeDrain = try #require(f.adapter.source)
            #expect(f.adapter.producerStreamDrained(runID: run))
            #expect(f.adapter.source !== beforeDrain)
            let drained = f.adapter.source
            #expect(!f.adapter.producerStreamDrained(runID: run))
            #expect(f.adapter.source === drained)
            #expect(await f.host.prepared == 0)
        }
    }

    #if canImport(UIKit)
    @Test(.timeLimit(.minutes(1)))
    func liveDataUpdatesRelayoutOriginalInlineDocument() async throws {
        try await verifyOriginalPublicationDocument(selectionEnabled: false)
    }

    @Test(.timeLimit(.minutes(1)))
    func liveDataUpdatesPreserveOriginalInlineTextSelection() async throws {
        try await verifyOriginalPublicationDocument(selectionEnabled: true)
    }
    #endif
}

private func originalA2UIPresentationFixtureURL() throws -> URL {
    let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("A2UIFixtures/form.jsonl")
    if FileManager.default.fileExists(atPath: source.path) { return source }
    #if SWIFT_PACKAGE
    if let url = Bundle.module.url(forResource: "form", withExtension: "jsonl",
                                   subdirectory: "A2UIFixtures") { return url }
    #endif
    for bundle in Bundle.allBundles {
        if let url = bundle.url(forResource: "form", withExtension: "jsonl",
                                subdirectory: "A2UIFixtures")
            ?? bundle.url(forResource: "form", withExtension: "jsonl") { return url }
    }
    throw NSError(domain: "HanlinA2UITestResource", code: 1,
                  userInfo: [NSLocalizedDescriptionKey: "Missing original A2UIFixtures/form.jsonl"])
}

private enum PublicationFixtureFailure: Error {
    case invalidState(String)
    case timedOut(String)
}

@MainActor
private func withPublicationFixture(
    additionalFrames: [String],
    body: @MainActor (PresentationFixture) async throws -> Void
) async throws {
    let f = try PresentationFixture(additionalFrames: additionalFrames)
    // Revoke synchronously even when a throwing/cancelled test exits before async cleanup.
    defer { f.adapter.invalidate(f.session.identity) }
    do {
        try await body(f)
        f.adapter.invalidate(f.session.identity)
        await f.session.invalidate()
    } catch {
        f.adapter.invalidate(f.session.identity)
        await f.session.invalidate()
        throw error
    }
}

@MainActor
private func bufferedPublicationEvents(_ f: PresentationFixture) async throws -> (UUID, [HanlinAgentEvent]) {
    let stream = try await f.session.stream(
        messages: [.init(role: .user, text: "Synthetic publication fixture")],
        modelReference: PresentationFixture.model)
    var completions = f.completed.makeAsyncIterator()
    let completion = try #require(await completions.next())
    var events: [HanlinAgentEvent] = []
    for try await event in stream { events.append(event) }
    return (completion.runID, events)
}

private func publicationFrame(_ operation: String, payload: [String: Any]) throws -> String {
    let bytes = try JSONSerialization.data(
        withJSONObject: ["version": "1.0", operation: payload], options: [.sortedKeys])
    return String(decoding: bytes, as: UTF8.self)
}

private func publicationData(_ path: String, value: Any, surfaceID: String = "form-a") throws -> String {
    try publicationFrame("updateDataModel", payload: ["surfaceId": surfaceID, "path": path, "value": value])
}

private func publicationBoundaryFrames() throws -> [String] {
    [
        try publicationData("/name", value: "Grace"),
        try publicationFrame("updateComponents", payload: ["surfaceId": "form-a", "components": [
            ["id": "greeting", "component": "Text", "text": "Structural text"]
        ]]),
        try publicationFrame("updateComponents", payload: ["surfaceId": "form-a", "components": [
            ["id": "greeting", "component": "Text", "text": ["@path": "/name"]]
        ]]),
        try publicationFrame("deleteSurface", payload: ["surfaceId": "form-a"]),
        try publicationFrame("createSurface", payload: [
            "surfaceId": "form-b", "catalogId": "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"
        ]),
        try publicationData("/name", value: "New surface", surfaceID: "form-b"),
        try publicationFrame("updateComponents", payload: ["surfaceId": "form-b", "components": [
            ["id": "root", "component": "Text", "text": "Another surface"]
        ]]),
        // A second distinct top-level member must remain an original ingress failure,
        // never an optimization hint. Raw duplicate-key policy is not reimplemented here.
        #"{"version":"1.0","updateDataModel":{"surfaceId":"form-b","path":"/name","value":"Rejected"},"extra":{}}"#,
        try publicationData("/name", value: "Must not revive", surfaceID: "form-b")
    ]
}

#if canImport(UIKit)
private struct PublicationGeometryScenario {
    let longName: String
    let frames: [String]

    init() throws {
        let longName = String(repeating: "Long bound content expands the original text component. ", count: 3)
        self.longName = longName
        let original = try String(contentsOf: originalA2UIPresentationFixtureURL(), encoding: .utf8)
            .split(separator: "\n").map(String.init)
        try #require(original.count == 3)
        let originalComponents = try #require(
            (try JSONSerialization.jsonObject(with: Data(original[2].utf8)) as? [String: Any])?["updateComponents"]
                as? [String: Any])
        let components = try #require(originalComponents["components"] as? [[String: Any]])
        func rows(_ count: Int) -> [[String: String]] {
            (0..<count).map { ["label": "Original template row \($0 + 1)"] }
        }
        frames = [
            try publicationData("/name", value: longName),
            try publicationData("/name", value: "Eve"),
            try publicationData("/name", value: ""),
            try publicationFrame("updateComponents", payload: ["surfaceId": "form-a", "components": [
                ["id": "fields", "component": "Column", "children": ["greeting", "name", "extra", "submit"]],
                ["id": "extra", "component": "Text", "text": "Added child\n\nSecond child paragraph\n\nThird child paragraph"]
            ]]),
            // The pinned official ChildList template form. Changing the array later is
            // updateDataModel, despite causing real descendant structure/height changes.
            try publicationFrame("updateComponents", payload: ["surfaceId": "form-a", "components": [
                ["id": "root", "component": "Column", "children": ["componentId": "row", "path": "/rows"]],
                ["id": "row", "component": "Text", "text": ["@path": "label"], "variant": "h5"]
            ]]),
            try publicationData("/rows", value: rows(6)),
            try publicationData("/rows", value: rows(2)),
            try publicationData("/rows", value: rows(0)),
            try publicationData("/rows", value: rows(6)),
            try publicationFrame("deleteSurface", payload: ["surfaceId": "form-a"]),
            try publicationFrame("createSurface", payload: [
                "surfaceId": "form-b", "catalogId": "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"
            ]),
            try publicationData("/name", value: "Replacement", surfaceID: "form-b"),
            try publicationFrame("updateComponents", payload: ["surfaceId": "form-b", "components": components])
        ]
    }
}

@MainActor
private struct PublicationDocumentRoot: View {
    let adapter: HanlinA2UIAgentPresentationAdapter
    let runID: UUID
    let messageID: UUID
    let selectionEnabled: Bool

    var body: some View {
        ScrollView {
            if let projection = adapter.source?.registeredProjection(runID: runID, messageID: messageID) {
                if selectionEnabled {
                    HanlinChatContentView(projection: projection)
                        .hanlinMarkdownConfiguration {
                            $0.withTextSelectionConfig(value: .init(isEnabled: true, continuousSelection: true))
                        }
                        .padding(12)
                } else {
                    HanlinChatContentView(projection: projection).padding(12)
                }
            }
        }
    }
}

@MainActor
private final class PublicationMountedDocument {
    let previousWindow: UIWindow
    let window: UIWindow
    let host: UIHostingController<PublicationDocumentRoot>

    init(fixture: PresentationFixture, runID: UUID, selectionEnabled: Bool) throws {
        let activeWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows).first(where: \.isKeyWindow)
        let previous = try #require(activeWindow, "The original native test app must provide an active key window")
        let scene = try #require(previous.windowScene)
        previousWindow = previous
        host = UIHostingController(rootView: PublicationDocumentRoot(
            adapter: fixture.adapter, runID: runID, messageID: fixture.messageID, selectionEnabled: selectionEnabled))
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.makeKeyAndVisible()
    }

    func close() {
        window.endEditing(true)
        window.isHidden = true
        window.rootViewController = nil
        previousWindow.makeKey()
    }
}

@MainActor
private func publicationDescendants<T: UIView>(_ type: T.Type, of root: UIView) -> [T] {
    var found: [T] = []
    var pending = [root]
    while let view = pending.popLast() {
        if let match = view as? T { found.append(match) }
        pending.append(contentsOf: view.subviews)
    }
    return found
}

@MainActor
private func publicationVisible(_ view: UIView, in window: UIWindow) -> Bool {
    guard view.window === window, !window.isHidden, view.bounds.width > 0, view.bounds.height > 0 else { return false }
    var visible = view.convert(view.bounds, to: window).intersection(window.bounds)
    var ancestor: UIView? = view
    while let current = ancestor {
        guard !current.isHidden, current.alpha > 0 else { return false }
        if current.clipsToBounds {
            visible = visible.intersection(current.convert(current.bounds, to: window))
        }
        ancestor = current.superview
    }
    return !visible.isNull && visible.width > 0 && visible.height > 0
}

@MainActor
private func publicationField(_ text: String, in window: UIWindow) -> UITextField? {
    let matches = publicationDescendants(UITextField.self, of: window)
        .filter { $0.text == text && publicationVisible($0, in: window) }
    return matches.count == 1 ? matches[0] : nil
}

@MainActor
private struct PublicationInlineGeometry {
    let document: UITextView
    let scroll: UIScrollView
    let height: CGFloat
    let afterY: CGFloat
    let contentHeight: CGFloat
    let scrollOffset: CGPoint
}

@MainActor
private func publicationTextRange(_ text: String, in view: UITextView) -> UITextRange? {
    let range = ((view.text ?? "") as NSString).range(of: text)
    guard range.location != NSNotFound,
          let start = view.position(from: view.beginningOfDocument, offset: range.location),
          let end = view.position(from: start, offset: range.length)
    else { return nil }
    return view.textRange(from: start, to: end)
}

@MainActor
private func publicationGeometry(in mounted: PublicationMountedDocument) -> PublicationInlineGeometry? {
    guard mounted.host.view.window === mounted.window, mounted.window.isKeyWindow else { return nil }
    let matches = publicationDescendants(UITextView.self, of: mounted.window).filter {
        ($0.text ?? "").contains("Before") && ($0.text ?? "").contains("After")
    }
    guard matches.count == 1, let document = matches.first,
          document.window === mounted.window, document.bounds.width > 0, document.bounds.height > 0,
          let attributed = document.attributedText
    else { return nil }
    var attachments = 0
    attributed.enumerateAttribute(.attachment, in: NSRange(location: 0, length: attributed.length)) { value, _, _ in
        if value is NSTextAttachment { attachments += 1 }
    }
    guard attachments == 1, let range = publicationTextRange("After", in: document) else { return nil }
    // Public UITextInput geometry only: never request TextKit-1 layoutManager or force layout.
    let rect = document.firstRect(for: range)
    guard rect.minY.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0,
          rect.minY > 0 else { return nil }
    var ancestor = document.superview
    var outerScroll: UIScrollView?
    while let view = ancestor {
        if let scroll = view as? UIScrollView, !(scroll is UITextView) { outerScroll = scroll; break }
        ancestor = view.superview
    }
    guard let scroll = outerScroll, scroll.window === mounted.window,
          scroll.bounds.width > 0, scroll.bounds.height > 0,
          scroll.contentSize.height.isFinite, scroll.contentSize.height > 0,
          scroll.contentSize.height + 1 >= document.bounds.height else { return nil }
    return .init(document: document, scroll: scroll, height: document.bounds.height,
        afterY: rect.minY, contentHeight: scroll.contentSize.height, scrollOffset: scroll.contentOffset)
}

@MainActor
private func awaitPublicationCondition(_ description: String, _ predicate: () -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(4))
    while !predicate() {
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw PublicationFixtureFailure.timedOut(description) }
        try await Task.sleep(for: .milliseconds(20))
    }
}

@MainActor
private func awaitPublicationGeometry(
    _ description: String, in mounted: PublicationMountedDocument,
    _ predicate: (PublicationInlineGeometry) -> Bool
) async throws -> PublicationInlineGeometry {
    let deadline = ContinuousClock.now.advanced(by: .seconds(4))
    var prior: PublicationInlineGeometry?
    while true {
        try Task.checkCancellation()
        if let geometry = publicationGeometry(in: mounted), predicate(geometry) {
            if let prior, prior.document === geometry.document, prior.scroll === geometry.scroll,
               abs(prior.height - geometry.height) < 0.25, abs(prior.afterY - geometry.afterY) < 0.25 {
                return geometry
            }
            prior = geometry
        } else {
            prior = nil
        }
        guard ContinuousClock.now < deadline else { throw PublicationFixtureFailure.timedOut(description) }
        // Test-local reads never publish state to the renderer, replace its root or force layout.
        try await Task.sleep(for: .milliseconds(20))
    }
}

@MainActor
private func selectPublicationPrefix(_ geometry: PublicationInlineGeometry) throws -> (Int, Int) {
    let view = geometry.document
    try #require(view.isSelectable && !view.isEditable)
    try #require(view.becomeFirstResponder())
    let range = try #require(publicationTextRange("Before", in: view))
    view.selectedTextRange = range
    let selected = try #require(view.selectedTextRange)
    try #require(view.text(in: selected) == "Before")
    return (view.offset(from: view.beginningOfDocument, to: selected.start),
            view.offset(from: selected.start, to: selected.end))
}

@MainActor
private func requirePublicationSelection(_ geometry: PublicationInlineGeometry, _ expected: (Int, Int)) throws {
    let view = geometry.document
    let selected = try #require(view.selectedTextRange)
    #expect(view.isFirstResponder)
    #expect(view.text(in: selected) == "Before")
    #expect(view.offset(from: view.beginningOfDocument, to: selected.start) == expected.0)
    #expect(view.offset(from: selected.start, to: selected.end) == expected.1)
}

@MainActor
private func verifyOriginalPublicationDocument(selectionEnabled: Bool) async throws {
    let scenario = try PublicationGeometryScenario()
    try await withPublicationFixture(additionalFrames: scenario.frames) { f in
        let (run, events) = try await bufferedPublicationEvents(f)
        let mounted = try PublicationMountedDocument(fixture: f, runID: run, selectionEnabled: selectionEnabled)
        defer { mounted.close() }
        var structuredCount = 0
        var partIDs: [UUID]?
        var field: UITextField?
        var live: HanlinA2UIResultProjection?
        var surface: SurfaceViewModel?
        var formRoot: ObjectIdentifier?
        var templateRoot: ObjectIdentifier?
        var baseline: PublicationInlineGeometry?
        var long: PublicationInlineGeometry?
        var short: PublicationInlineGeometry?
        var emptyText: PublicationInlineGeometry?
        var addedChild: PublicationInlineGeometry?
        var emptyTemplate: PublicationInlineGeometry?
        var sixRows: PublicationInlineGeometry?
        var twoRows: PublicationInlineGeometry?
        var selection: (Int, Int)?
        var observations: [[String: Any]] = []
        for event in events {
            guard case .structuredPart(let part) = event.event else {
                _ = try f.adapter.receive(event)
                continue
            }
            structuredCount += 1
            let previous = f.adapter.source
            try #require(try f.adapter.receive(event))
            let current = try #require(f.adapter.source)
            let isDataStep = [UInt64(2), 5, 6, 7, 10, 11, 12, 13, 16].contains(part.sequence)
            if isDataStep {
                try #require(current === previous, "The actual data event must not replace the original source")
            } else {
                try #require(current !== previous, "Text, root and wire structural events must still publish")
            }
            let message = try #require(current.registeredProjection(runID: run, messageID: f.messageID))
            if part.sequence >= 4 {
                try #require(message.plainText == "BeforeAfter")
                if let partIDs { try #require(message.parts.map(\.id) == partIDs) }
                else { partIDs = message.parts.map(\.id) }
            }
            var observed: PublicationInlineGeometry?
            switch part.sequence {
            case 1:
                let projection = try #require(message.surface(for: message.parts[1]))
                live = projection
                surface = try #require(projection.surface("form-a"))
                #expect(surface?.rootNode == nil)
                try await awaitPublicationCondition("Mounted Before text before root arrival") {
                    mounted.host.view.window === mounted.window &&
                    publicationDescendants(UITextView.self, of: mounted.window).contains {
                        ($0.text ?? "").contains("Before") && publicationVisible($0, in: mounted.window)
                    }
                }
                #expect(publicationDescendants(UITextField.self, of: mounted.window).isEmpty)
            case 3:
                // Observe real root arrival before the later After-text publication can mask it.
                try await awaitPublicationCondition("Original form root arrival") {
                    publicationField("Ada", in: mounted.window) != nil
                }
                formRoot = try #require(surface?.rootNode).identity
            case 4:
                let value = try await awaitPublicationGeometry("Initial original inline form", in: mounted) { _ in
                    publicationField("Ada", in: mounted.window) != nil
                }
                baseline = value; observed = value
                field = try #require(publicationField("Ada", in: mounted.window))
                if selectionEnabled { selection = try selectPublicationPrefix(value) }
            case 5, 6, 7:
                let original = try #require(baseline)
                let originalField = try #require(field)
                let expected = part.sequence == 5 ? scenario.longName : (part.sequence == 6 ? "Eve" : "")
                let lastLong = long
                let lastShort = short
                let value = try await awaitPublicationGeometry("Bound form text and outer geometry", in: mounted) { value in
                    guard value.document === original.document, value.scroll === original.scroll,
                          originalField.text == expected, publicationVisible(originalField, in: mounted.window)
                    else { return false }
                    if part.sequence == 5 {
                        return value.height > original.height + 1 && value.afterY > original.afterY + 1
                    }
                    if part.sequence == 6, let lastLong {
                        return value.height < lastLong.height - 1 && value.afterY < lastLong.afterY - 1
                    }
                    if part.sequence == 7, let lastShort {
                        return value.height <= lastShort.height + 1 && value.afterY <= lastShort.afterY + 1
                    }
                    return false
                }
                #expect(live?.surface("form-a") === surface)
                #expect(surface?.rootNode?.identity == formRoot)
                #expect(try f.node(try #require(live), id: "greeting").string(for: "text") == expected)
                #expect(abs(value.scrollOffset.y - original.scrollOffset.y) <= 1)
                if let selection { try requirePublicationSelection(value, selection) }
                if part.sequence == 5 { long = value }
                if part.sequence == 6 { short = value }
                if part.sequence == 7 { emptyText = value }
                observed = value
            case 8:
                let old = try #require(emptyText)
                let value = try await awaitPublicationGeometry("Added original child changes downstream geometry", in: mounted) {
                    $0.height > old.height + 1 && $0.afterY > old.afterY + 1
                }
                addedChild = value; observed = value
                #expect(try f.node(try #require(live), id: "extra").string(for: "text")?.contains("Added child") == true)
            case 9:
                let old = try #require(addedChild)
                let value = try await awaitPublicationGeometry("Original empty-template baseline", in: mounted) {
                    surface?.rootNode?.type == "Column" && surface?.rootNode?.allChildNodes.isEmpty == true &&
                    $0.height < old.height - 1 && $0.afterY < old.afterY - 1
                }
                // The neutral wrapper retains its real controls; this baseline is not zero.
                emptyTemplate = value; observed = value
                templateRoot = try #require(surface?.rootNode).identity
                selection = selectionEnabled ? try selectPublicationPrefix(value) : nil
            case 10, 11, 12, 13:
                let empty = try #require(emptyTemplate)
                let many = sixRows
                let fewer = twoRows
                let count = part.sequence == 11 ? 2 : (part.sequence == 12 ? 0 : 6)
                let value = try await awaitPublicationGeometry("Data-driven template children and original outer geometry", in: mounted) { value in
                    guard value.document === empty.document, value.scroll === empty.scroll,
                          surface?.rootNode?.allChildNodes.count == count else { return false }
                    if part.sequence == 10 || part.sequence == 13 {
                        return value.height > empty.height + 1 && value.afterY > empty.afterY + 1
                    }
                    if part.sequence == 11, let many {
                        return value.height < many.height - 1 && value.afterY < many.afterY - 1 &&
                            value.height > empty.height + 1 && value.afterY > empty.afterY + 1
                    }
                    if part.sequence == 12, let fewer {
                        return value.height < fewer.height - 1 && value.afterY < fewer.afterY - 1 &&
                            abs(value.height - empty.height) <= 1 && abs(value.afterY - empty.afterY) <= 1
                    }
                    return false
                }
                #expect(live?.surface("form-a") === surface)
                #expect(surface?.rootNode?.identity == templateRoot)
                #expect(abs(value.scrollOffset.y - empty.scrollOffset.y) <= 1)
                if let selection { try requirePublicationSelection(value, selection) }
                if part.sequence == 10 || part.sequence == 13 { sixRows = value }
                if part.sequence == 11 { twoRows = value }
                observed = value
            case 14:
                let old = try #require(sixRows)
                let empty = try #require(emptyTemplate)
                #expect(live?.surface("form-a") == nil)
                observed = try await awaitPublicationGeometry("Structural deletion collapses original inline content", in: mounted) {
                    $0.height < old.height - 1 && $0.afterY < old.afterY - 1 &&
                    $0.height <= empty.height + 1 && $0.afterY <= empty.afterY + 1
                }
            case 15:
                #expect(live?.surfaceIDs == ["form-b"])
                #expect(live?.surface("form-b")?.rootNode == nil)
            case 17:
                try await awaitPublicationCondition("A legal different surface renders its original form") {
                    publicationField("Replacement", in: mounted.window) != nil
                }
                observed = try await awaitPublicationGeometry("Replacement original inline form", in: mounted) { _ in true }
                #expect(live?.surface("form-b") !== surface)
                #expect(live?.surface("form-a") == nil)
            default: break
            }
            if let value = observed {
                observations.append([
                    "sequence": part.sequence, "documentHeight": Double(value.height),
                    "afterTextY": Double(value.afterY), "outerScrollContentHeight": Double(value.contentHeight),
                    "scrollOffsetY": Double(value.scrollOffset.y),
                    "documentIdentity": String(describing: ObjectIdentifier(value.document)),
                    "sourceIdentity": String(describing: ObjectIdentifier(current))
                ])
            }
        }
        try #require(structuredCount == 18)
        #expect(f.adapter.producerStreamDrained(runID: run))
        #expect(await f.host.prepared == 0)
        let report: [String: Any] = [
            "selectionEnabledThroughOriginalConfiguration": selectionEnabled,
            "windowWidth": Double(mounted.window.bounds.width), "windowHeight": Double(mounted.window.bounds.height),
            "source": "original Session and HanlinChatContentView inline Markdown host",
            "observations": observations,
            "scope": "Programmatic native values/geometry/selection; no physical gestures, FPS or measured speed improvement"
        ]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        print("HANLIN_A2UI_PUBLICATION_GEOMETRY: " + String(decoding: bytes, as: UTF8.self))
    }
}
#endif

#endif
