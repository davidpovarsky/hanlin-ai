#if HANLIN_A2UI_POC
import AI_Hanlin
import A2UICore
import A2UIJSON
import A2UISwiftUI
import AISDKProvider
import BasicCatalogSwiftUI
import Foundation
import HanlinA2UI
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinPresentationKit
import Observation
import SwiftUI
import Testing

/// Literal test data and an original ComponentImplementation, not an alternate processor or form
/// store. The public-consumer tests feed these same frames through their existing engine fixture.
@MainActor
enum A2UICatalogConfigurationFixture {
    static let reference = PresentationReference("test.host-fields", version: 1)
    static let catalogID = "https://example.test/a2ui/host-fields/v1"
    static let componentName = "HostCatalogField"
    static let surfaceID = "host-form"

    static func component(
        named name: String = componentName,
        onBuild: @escaping @MainActor (Node) -> Void = { _ in }
    ) throws -> ComponentImplementation {
        let quotedName = String(decoding: try JSONEncoder().encode(name), as: UTF8.self)
        let api = AnyComponentAPI(name: name, schema: try .init(instance: """
        {
          "type":"object",
          "properties":{
            "id":{"type":"string","maxLength":128},
            "component":{"const":\(quotedName)},
            "label":{"type":"string"},
            "value":{"$ref":"https://a2ui.org/specification/v1_0/common_types.json#/$defs/DynamicString","anyOf":[
              {"type":"string"},
              {"type":"object","properties":{"@path":{"type":"string"}},
               "required":["@path"],"additionalProperties":false}
            ]}
          },
          "required":["component","label","value"],
          "additionalProperties":false
        }
        """, remoteSchemas: A2UICommonSchema.allSchemas))
        return ComponentImplementation(api: api) { node in
            onBuild(node)
            return A2UITextField(node: node)
        }
    }

    static func configuration(
        onBuild: @escaping @MainActor (Node) -> Void = { _ in }
    ) throws -> HanlinA2UICatalogConfiguration {
        let implementation = try component(onBuild: onBuild)
        let installed = try HanlinA2UICatalogExtension(
            reference: reference, catalogID: catalogID, components: [implementation]
        )
        return try HanlinA2UICatalogConfiguration(extensions: [installed])
    }

    static let frames = [
        #"{"version":"1.0","createSurface":{"surfaceId":"host-form","catalogId":"https://example.test/a2ui/host-fields/v1"}}"#,
        #"{"version":"1.0","updateDataModel":{"surfaceId":"host-form","path":"/","value":{"name":"Initial"}}}"#,
        #"{"version":"1.0","updateComponents":{"surfaceId":"host-form","components":[{"id":"root","component":"HostCatalogField","label":"Host field","value":{"@path":"/name"}}]}}"#
    ]

    static func parts(message: UUID = UUID(), part: UUID = UUID()) throws -> [HanlinChatStructuredPart] {
        try frames.enumerated().map { index, json in
            try .init(messageID: message, partID: part, sequence: UInt64(index),
                      payload: .a2uiMessage(protocolVersion: "1.0", json: Data(json.utf8)))
        }
    }
}

// This file deliberately uses normal imports and qualified public facade/projection
// types. It can be compiled as a consumer without @testable access to AI_Hanlin.
private typealias PublicConsumer = AI_Hanlin.HanlinA2UIPresentationConsumer

@Suite("Original public A2UI consumer boundary", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct HanlinA2UIPublicConsumerTests {
    @Test
    func publicFacadePreservesBufferedCompletionBeforeConsumerDrain() async throws {
        try await withFixture { fixture in
            let (stream, completion) = try await fixture.bufferedStream()
            #expect(fixture.callbacks.completions == 1)
            #expect(fixture.consumer.source?.registeredProjection(
                runID: completion.runID, messageID: fixture.messageID
            ) == nil, "Completion alone must not invent content before buffered events are consumed.")
            var acceptedMetadata = false
            var acceptedVisibleRoot = false
            for try await event in stream {
                let admitted = try fixture.consumer.receive(event)
                if case .structuredPart(let part) = event.event,
                   case .a2uiMessage = part.payload, admitted {
                    let visible = fixture.consumer.hasRenderableModelPart(runID: event.runID, part: part)
                    acceptedMetadata = acceptedMetadata || !visible
                    acceptedVisibleRoot = acceptedVisibleRoot || visible
                }
            }
            #expect(acceptedMetadata && acceptedVisibleRoot)
            let message = try #require(fixture.consumer.source?.projection(
                runID: completion.runID, messageID: fixture.messageID, text: "BeforeAfter"
            ))
            #expect(message.parts.count == 3 && message.plainText == "BeforeAfter")
            let surface = try #require(message.surface(for: message.parts[1]))
            #expect(!surface.isReceivingFinished && !surface.isReadOnly)
            #expect(fixture.consumer.producerStreamDrained(runID: completion.runID))
            #expect(!fixture.consumer.producerStreamDrained(runID: completion.runID))
            #expect(surface.isReceivingFinished && !surface.isReadOnly)
            #expect(fixture.consumer.isCurrent(surface.key))
            #expect(surface.key.origin == .model(messageID: fixture.messageID))
            #expect(surface.key.resultID == fixture.surfacePartID && surface.key.callID == nil)
        }
    }

    @Test
    func publicFacadeForwardsOriginalActionWithoutAutoDispatch() async throws {
        try await withFixture { fixture in
            let (run, _) = try await fixture.completeBufferedRun()
            let projection = try fixture.projection(run)
            A2UITextField(node: try fixture.node(projection, id: "name"))
                .valueBinding.wrappedValue = "Original public input"
            let action = try #require(try fixture.node(projection, id: "submit")
                .action(for: "action", userActivation: true))
            action()
            var actions = fixture.actions.makeAsyncIterator()
            let received = try #require(await actions.next())
            #expect(received.key == projection.key && fixture.consumer.isCurrent(received.key))
            #expect(received.request.origin == .init(
                session: fixture.session.identity, runID: run,
                messageID: fixture.messageID, partID: fixture.surfacePartID
            ))
            let json = try JSONSerialization.jsonObject(
                with: received.request.arguments.canonicalJSONData()
            ) as? [String: Any]
            #expect((json?["context"] as? [String: Any])?["name"] as? String == "Original public input")
            #expect(await fixture.host.prepared == 0)
            #expect(await fixture.host.executed == 0)

            // The caller explicitly uses the same original Session after receiving
            // the request. The presentation callback must not start this operation.
            let next = try await fixture.session.continueInteraction(
                received.request, messages: [], modelReference: PublicPresentationFixture.model
            )
            var nextRun: UUID?
            for try await event in next {
                #expect(event.runID != run && event.interactionOrigin == received.request.origin)
                nextRun = event.runID
                _ = try fixture.consumer.receive(event)
            }
            let nextID = try #require(nextRun)
            #expect(fixture.consumer.producerStreamDrained(runID: nextID))
            #expect(try fixture.projection(nextID).key != projection.key)
            #expect(await fixture.host.prepared == 1)
            #expect(await fixture.host.executed == 0)
            #expect(fixture.callbacks.completions == 2,
                    "The original owner's preexisting completion callback must survive construction.")
            await fixture.close()
            #expect(fixture.callbacks.invalidations == 1,
                    "The original owner's invalidation callback must also remain composed.")
        }
    }

    @Test
    func publicReadOnlyReplayAndInvalidationKeepExactAuthorityBoundary() async throws {
        try await withFixture { fixture in
            let (run, events) = try await fixture.completeBufferedRun()
            let projection = try fixture.projection(run)
            let saved = try #require(await fixture.persistence.load(
                fixture.session.identity.conversationID, namespace: fixture.session.identity.context.namespace
            ))
            let restored = try JSONDecoder().decode(
                HanlinConversationRecord.self, from: JSONEncoder().encode(saved)
            )
            #expect(saved == restored)
            let history = PublicConsumer(readOnly: fixture.session.identity)
            defer { history.invalidate(history.identity) }
            try history.replay(restored, runID: run, messageID: fixture.messageID)
            let historicalMessage = try #require(history.source?.projection(
                runID: run, messageID: fixture.messageID, text: "BeforeAfter"
            ))
            let historicalSurface = try #require(historicalMessage.surface(for: historicalMessage.parts[1]))
            #expect(historicalSurface.isReadOnly && !history.isCurrent(historicalSurface.key))
            let originalEvent = try #require(events.first { if case .structuredPart = $0.event { return true }; return false })
            do {
                _ = try history.receive(originalEvent)
                Issue.record("Read-only history admitted a live Session event.")
            } catch { /* The public boundary propagates the original admission error. */ }

            fixture.consumer.invalidate(.init(
                conversationID: UUID(), context: fixture.session.identity.context
            ))
            #expect(fixture.consumer.isCurrent(projection.key),
                    "An unrelated identity must not retire this original generation.")
            let action = try #require(try fixture.node(projection, id: "submit")
                .action(for: "action", userActivation: true))
            action()
            var actions = fixture.actions.makeAsyncIterator()
            let pending = try #require(await actions.next())
            fixture.consumer.invalidate(fixture.session.identity)
            #expect(projection.isClosed && !fixture.consumer.isCurrent(pending.key))
            #expect(!historicalSurface.isClosed && historicalSurface.isReadOnly)
            #expect(fixture.consumer.source?.projection(
                runID: run, messageID: fixture.messageID, text: "BeforeAfter"
            )?.plainText == "BeforeAfter")
            do {
                _ = try await fixture.session.continueInteraction(
                    pending.request, messages: [], modelReference: PublicPresentationFixture.model
                )
                Issue.record("A queued action retained authority after public presentation invalidation.")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(await fixture.host.prepared == 0)
            #expect(await fixture.host.executed == 0)
            #expect(try await fixture.persistence.load(
                fixture.session.identity.conversationID, namespace: fixture.session.identity.context.namespace
            ) == saved)
        }
    }

    @Test
    func publicSourceReplacementRemainsObserved() async throws {
        try await withFixture { fixture in
            let (stream, completion) = try await fixture.bufferedStream()
            let firstChange = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            defer { firstChange.continuation.finish() }
            withObservationTracking {
                _ = fixture.consumer.source
            } onChange: {
                firstChange.continuation.yield(())
            }

            var iterator = stream.makeAsyncIterator()
            var firstPart: HanlinAgentEvent?
            while let event = try await iterator.next() {
                let admitted = try fixture.consumer.receive(event)
                if admitted { firstPart = event; break }
            }
            let admittedPart = try #require(firstPart)
            var changes = firstChange.stream.makeAsyncIterator()
            _ = try #require(await changes.next())
            let firstSource = try #require(fixture.consumer.source)
            #expect(firstSource.registeredProjection(
                runID: completion.runID, messageID: fixture.messageID
            )?.plainText == "Before")
            #expect(try fixture.consumer.receive(admittedPart) == false)
            #expect(fixture.consumer.source === firstSource,
                    "An exact canonical duplicate must not manufacture another publication.")

            while let event = try await iterator.next() { _ = try fixture.consumer.receive(event) }
            #expect(fixture.consumer.producerStreamDrained(runID: completion.runID))
            let completeSource = try #require(fixture.consumer.source)
            #expect(completeSource !== firstSource)
            let complete = try #require(completeSource.projection(
                runID: completion.runID, messageID: fixture.messageID, text: "BeforeAfter"
            ))
            let projection = try #require(complete.surface(for: complete.parts[1]))

            let invalidationChange = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            defer { invalidationChange.continuation.finish() }
            withObservationTracking {
                _ = fixture.consumer.source
            } onChange: {
                invalidationChange.continuation.yield(())
            }
            fixture.consumer.invalidate(fixture.session.identity)
            var invalidations = invalidationChange.stream.makeAsyncIterator()
            _ = try #require(await invalidations.next())
            #expect(fixture.consumer.source !== completeSource && projection.isClosed)
            #expect(complete.surface(for: complete.parts[1]) == nil,
                    "An old public source cannot revive the discarded generation.")
            #expect(fixture.consumer.source?.projection(
                runID: completion.runID, messageID: fixture.messageID, text: "BeforeAfter"
            )?.plainText == "BeforeAfter")
        }
    }

    @Test
    func publicCompleteBatchCallbackUsesOriginalNoEffectsValidation() async throws {
        try await withFixture { fixture in
            let callback: @MainActor @Sendable ([HanlinChatStructuredPart]) throws -> Void =
                PublicConsumer.validateCompleteParts
            let response = HanlinNativeStructuredResponse(
                messageID: fixture.messageID, validateCompleteParts: callback
            )
            #expect(response.messageID == fixture.messageID)
            try callback(fixture.canonical)
            let malformed = try HanlinChatStructuredPart(
                messageID: UUID(), partID: UUID(), sequence: 0,
                payload: .a2uiMessage(protocolVersion: "1.0", json: Data("{".utf8))
            )
            do {
                try callback(fixture.canonical + [malformed])
                Issue.record("The public callback accepted a malformed whole batch.")
            } catch { /* Keep the original finite validator failure. */ }
            #expect(fixture.consumer.source == nil)
            #expect(fixture.callbacks.completions == 0)
            #expect(await fixture.host.prepared == 0)
            #expect(await fixture.host.executed == 0)
            #expect(try await fixture.persistence.load(
                fixture.session.identity.conversationID, namespace: fixture.session.identity.context.namespace
            ) == nil)
        }
    }

    @Test
    func configuredPublicRunAndReplayUseTheInstalledOriginalCatalog() async throws {
        let configuration = try A2UICatalogConfigurationFixture.configuration()
        try await withFixture(frames: A2UICatalogConfigurationFixture.frames) { fixture in
            let (stream, completion) = try await fixture.bufferedStream()
            try fixture.consumer.bindCatalogs(configuration, forRun: completion.runID)
            #expect(throws: HanlinA2UICatalogConfigurationError.configurationAlreadyBound) {
                try fixture.consumer.bindCatalogs(.standard, forRun: completion.runID)
            }
            for try await event in stream { _ = try fixture.consumer.receive(event) }
            #expect(fixture.consumer.producerStreamDrained(runID: completion.runID))
            let projection = try fixture.projection(completion.runID)
            let root = try #require(projection.surface(A2UICatalogConfigurationFixture.surfaceID)?.rootNode)
            #expect(root.type == A2UICatalogConfigurationFixture.componentName)
            #expect(projection.key.origin == .model(messageID: fixture.messageID))
            A2UITextField(node: root).valueBinding.wrappedValue = "Local original binding"
            #expect(root.string(for: "value") == "Local original binding")

            let stored = try await fixture.persistence.load(fixture.session.identity.conversationID,
                namespace: fixture.session.identity.context.namespace)
            let saved = try #require(stored)
            let history = PublicConsumer(readOnly: fixture.session.identity)
            let unconfigured = PublicConsumer(readOnly: fixture.session.identity)
            defer {
                history.invalidate(history.identity)
                unconfigured.invalidate(unconfigured.identity)
            }
            // The host supplies the same historical snapshot; the consumer never selects current
            // profiles or infers a catalog from record.model or model-authored catalog IDs.
            try history.bindCatalogs(configuration, forRun: completion.runID)
            try history.replay(saved, runID: completion.runID, messageID: fixture.messageID)
            let message = try #require(history.source?.projection(
                runID: completion.runID, messageID: fixture.messageID, text: "BeforeAfter"
            ))
            let restored = try #require(message.surface(for: message.parts[1]))
            #expect(restored.isReadOnly && !history.isCurrent(restored.key))
            #expect(restored.surface(A2UICatalogConfigurationFixture.surfaceID)?.rootNode?.type
                == A2UICatalogConfigurationFixture.componentName)
            #expect(restored.surface(A2UICatalogConfigurationFixture.surfaceID)?.rootNode?.string(for: "value")
                == "Initial", "Local editing must not overwrite the canonical persisted frames.")
            #expect(throws: HanlinA2UICatalogConfigurationError.configurationAlreadyBound) {
                try history.bindCatalogs(.standard, forRun: completion.runID)
            }
            try unconfigured.replay(saved, runID: completion.runID, messageID: fixture.messageID)
            let unavailable = try #require(unconfigured.source?.projection(
                runID: completion.runID, messageID: fixture.messageID, text: "BeforeAfter"
            ))
            #expect(unavailable.surface(for: unavailable.parts[1]) == nil)
            #expect(await fixture.host.prepared == 0)
            #expect(await fixture.host.executed == 0)
            let unchanged = try await fixture.persistence.load(fixture.session.identity.conversationID,
                namespace: fixture.session.identity.context.namespace)
            #expect(unchanged == saved)
        }
    }

    @Test
    func firstLegacyTextPartFreezesStandardBeforeA2UIArrival() async throws {
        let configuration = try A2UICatalogConfigurationFixture.configuration()
        try await withFixture { fixture in
            let (stream, completion) = try await fixture.bufferedStream()
            var iterator = stream.makeAsyncIterator()
            var first: HanlinAgentEvent?
            while let event = try await iterator.next() {
                let admitted = try fixture.consumer.receive(event)
                if admitted { first = event; break }
            }
            let event = try #require(first)
            guard case .structuredPart(let part) = event.event, case .textDelta("Before") = part.payload else {
                Issue.record("The original public fixture did not begin with its text part."); return
            }
            #expect(throws: HanlinA2UICatalogConfigurationError.configurationAlreadyBound) {
                try fixture.consumer.bindCatalogs(configuration, forRun: event.runID)
            }
            while let event = try await iterator.next() { _ = try fixture.consumer.receive(event) }
            #expect(fixture.consumer.producerStreamDrained(runID: completion.runID))
            let projection = try fixture.projection(completion.runID)
            #expect(projection.surface("form-a")?.rootNode != nil)
            #expect(!projection.isReadOnly && fixture.consumer.isCurrent(projection.key))
        }
    }

    @Test
    func unusedPublicBindingsShareTheOriginalRunBudgetAndInvalidationBoundary() async throws {
        try await withFixture { fixture in
            let history = PublicConsumer(readOnly: fixture.session.identity)
            defer { history.invalidate(history.identity) }
            for _ in 0..<HanlinA2UIContentLimits.maximumRuns {
                try history.bindCatalogs(.standard, forRun: UUID())
            }
            #expect(history.source == nil, "A catalog binding must not fabricate a content publication.")
            do {
                try history.bindCatalogs(.standard, forRun: UUID())
                Issue.record("Bound but unused runs escaped the original run limit.")
            } catch { /* The original adapter's resource-limit error remains finite and unchanged. */ }
            do {
                try history.bindCatalogs(.standard, forRun: UUID())
                Issue.record("A resource-invalidated consumer regained admission.")
            } catch {}
            #expect(fixture.callbacks.completions == 0)
            #expect(await fixture.host.prepared == 0)
            #expect(await fixture.host.executed == 0)
            let saved = try await fixture.persistence.load(fixture.session.identity.conversationID,
                namespace: fixture.session.identity.context.namespace)
            #expect(saved == nil)
        }
    }

    @Test
    func configuredPublicCompleteCallbackKeepsTheOldNamedCallbackAndNoEffects() async throws {
        let configuration = try A2UICatalogConfigurationFixture.configuration()
        let custom = try A2UICatalogConfigurationFixture.parts()
        try await withFixture { fixture in
            let original: @MainActor @Sendable ([HanlinChatStructuredPart]) throws -> Void =
                PublicConsumer.validateCompleteParts(_:)
            let configured: @MainActor @Sendable ([HanlinChatStructuredPart]) throws -> Void = { parts in
                try PublicConsumer.validateCompleteParts(parts, catalogs: configuration)
            }
            let response = HanlinNativeStructuredResponse(
                messageID: custom[0].messageID, validateCompleteParts: configured
            )
            #expect(response.messageID == custom[0].messageID)
            try configured(custom)
            try original(fixture.canonical)
            do {
                try original(custom)
                Issue.record("The original standard callback admitted an uninstalled custom catalog.")
            } catch {}
            #expect(fixture.consumer.source == nil)
            #expect(fixture.callbacks.completions == 0)
            #expect(await fixture.host.prepared == 0)
            #expect(await fixture.host.executed == 0)
        }
    }

    private func withFixture(
        frames: [String], _ body: @MainActor (PublicPresentationFixture) async throws -> Void
    ) async throws {
        let fixture = try PublicPresentationFixture(frames: frames)
        do {
            try await body(fixture)
            await fixture.close()
        } catch {
            await fixture.close()
            throw error
        }
    }

    private func withFixture(
        _ body: @MainActor (PublicPresentationFixture) async throws -> Void
    ) async throws {
        let fixture = try PublicPresentationFixture()
        do {
            try await body(fixture)
            await fixture.close()
        } catch {
            await fixture.close()
            throw error
        }
    }
}

/// The fixture uses the original public engine and Session boundaries. This custom
/// test transport is not a production arbitrary-provider capability declaration.
private struct PublicPresentationModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "public-presentation"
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

private actor PublicPresentationHost: HanlinHostIntegration, HanlinHostInteractionSource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    let captured: HanlinHostContext
    private(set) var prepared = 0
    private(set) var executed = 0
    init(_ context: HanlinHostContext) { captured = context }
    func context(for session: HanlinHostSession) async -> HanlinHostContext { captured }
    func catalog(for context: HanlinHostContext) async -> HanlinHostCatalog {
        .init(revision: .init(1), context: context, tools: [])
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        executed += 1
        throw HanlinHostError.denied
    }
    func cancel(_ invocation: HanlinToolInvocationID) async {}
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        throw HanlinHostError.denied
    }
    func prepareInteraction(_ request: HanlinHostInteractionRequest) async throws -> HanlinHostInteractionContinuation {
        guard request.origin.session.context == captured, request.actionID == "submit",
              case .object = request.arguments else { throw HanlinHostError.denied }
        prepared += 1
        return .init(userMessage: "Explicit fixture form submission")
    }
}

@MainActor
private final class PublicCallbackReceipt {
    var completions = 0
    var invalidations = 0
}

private struct PublicPresentationAction: Sendable {
    let request: HanlinHostInteractionRequest
    let key: HanlinA2UI.HanlinA2UIResultKey
}

@MainActor
private final class PublicPresentationFixture {
    static let model = HanlinModelReference(provider: "fixture", modelID: "public-presentation")
    let messageID: UUID
    let surfacePartID: UUID
    let canonical: [HanlinChatStructuredPart]
    let host: PublicPresentationHost
    let persistence: HanlinInMemoryConversationStore
    let session: HanlinAgentSession
    let consumer: PublicConsumer
    let callbacks: PublicCallbackReceipt
    let completions: AsyncStream<HanlinAgentRunCompletion>
    let actions: AsyncStream<PublicPresentationAction>

    init(frames suppliedFrames: [String]? = nil) throws {
        let messageID = UUID(), partID = UUID()
        self.messageID = messageID
        self.surfacePartID = partID
        let frames: [String]
        if let suppliedFrames {
            frames = suppliedFrames
        } else {
            frames = try String(contentsOf: publicA2UIFormFixtureURL(), encoding: .utf8)
                .split(whereSeparator: \.isNewline).map(String.init)
        }
        var parts = [try HanlinChatStructuredPart(
            messageID: messageID, partID: UUID(), sequence: 0, payload: .textDelta("Before")
        )]
        for (index, json) in frames.enumerated() {
            parts.append(try .init(
                messageID: messageID, partID: partID, sequence: UInt64(index + 1),
                payload: .a2uiMessage(protocolVersion: "1.0", json: Data(json.utf8))
            ))
        }
        parts.append(try .init(
            messageID: messageID, partID: UUID(), sequence: UInt64(parts.count), payload: .textDelta("After")
        ))
        canonical = parts
        let namespace = try HanlinConversationNamespace(app: "public-consumer-proof",
            account: "fixture", workspace: "fixture", space: "fixture")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let host = PublicPresentationHost(context)
        self.host = host
        let persistence = HanlinInMemoryConversationStore()
        self.persistence = persistence
        let engine = HanlinAISDKAgentEngine(
            configuration: .init(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: ""),
            model: .v3(PublicPresentationModel(parts: try parts.map { .custom(try $0.providerContent()) })),
            descriptor: .init(kind: .openAICompatible, modelID: Self.model.modelID,
                baseURL: URL(filePath: "/fixture"), structuredPartChannel: HanlinChatStructuredPart.channel)
        )
        let session = HanlinAgentSession(
            identity: .init(conversationID: UUID(), context: context), host: host,
            engine: engine, store: persistence
        )
        self.session = session
        let callbacks = PublicCallbackReceipt()
        self.callbacks = callbacks
        session.onRunCompletion = { _ in callbacks.completions += 1 }
        session.onSessionInvalidated = { _ in callbacks.invalidations += 1 }
        let completionPair = AsyncStream<HanlinAgentRunCompletion>.makeStream()
        let actionPair = AsyncStream<PublicPresentationAction>.makeStream()
        completions = completionPair.stream
        actions = actionPair.stream
        let consumer = PublicConsumer(session: session) { request, key in
            actionPair.continuation.yield(.init(request: request, key: key))
        }
        self.consumer = consumer
        let priorCompletion = session.onRunCompletion
        let priorInvalidation = session.onSessionInvalidated
        // This is the existing owner explicitly composing its own callbacks,
        // after construction has had the chance to preserve or erase them.
        session.onRunCompletion = { completion in
            priorCompletion?(completion)
            consumer.completed(completion)
            completionPair.continuation.yield(completion)
        }
        session.onSessionInvalidated = { identity in
            priorInvalidation?(identity)
            consumer.invalidate(identity)
        }
    }

    func bufferedStream() async throws -> (AsyncThrowingStream<HanlinAgentEvent, Error>, HanlinAgentRunCompletion) {
        let stream = try await session.stream(
            messages: [.init(role: .user, text: "Original public fixture")], modelReference: Self.model
        )
        var completed = completions.makeAsyncIterator()
        let completion = try #require(await completed.next())
        return (stream, completion)
    }

    func completeBufferedRun() async throws -> (UUID, [HanlinAgentEvent]) {
        let (stream, completion) = try await bufferedStream()
        var events = [HanlinAgentEvent]()
        for try await event in stream {
            events.append(event)
            _ = try consumer.receive(event)
        }
        #expect(consumer.producerStreamDrained(runID: completion.runID))
        return (completion.runID, events)
    }

    func projection(_ run: UUID) throws -> HanlinA2UI.HanlinA2UIResultProjection {
        let message = try #require(consumer.source?.projection(
            runID: run, messageID: messageID, text: "BeforeAfter"
        ))
        return try #require(message.surface(for: message.parts[1]))
    }

    func node(_ projection: HanlinA2UI.HanlinA2UIResultProjection, id: String) throws -> Node {
        var pending = [try #require(projection.surface("form-a")?.rootNode)]
        while let item = pending.popLast() {
            if item.id == id { return item }
            pending.append(contentsOf: item.allChildNodes)
        }
        throw HanlinHostError.invalidRecord
    }

    func close() async {
        consumer.invalidate(session.identity)
        // Started fixture runs have already reached the original completion callback.
        // Use the baseline public lifetime API; this fixture performs no native work.
        await session.invalidate()
    }
}

private func publicA2UIFormFixtureURL() throws -> URL {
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
    throw NSError(domain: "HanlinA2UIPublicTestResource", code: 1,
                  userInfo: [NSLocalizedDescriptionKey: "Missing original A2UIFixtures/form.jsonl"])
}
#endif
