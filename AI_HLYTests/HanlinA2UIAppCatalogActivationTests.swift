#if HANLIN_A2UI_POC && canImport(UIKit)
import A2UICore
import AISDKProvider
import Foundation
import HanlinA2UI
import HanlinAgentActivityCore
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import SwiftData
import Testing
@testable import AI_Hanlin

private actor A2UIActivationModelLog {
    private(set) var systems: [[String]] = []
    func record(_ options: LanguageModelV3CallOptions) {
        systems.append(options.prompt.compactMap {
            if case .system(let text, _) = $0 { return text }
            return nil
        })
    }
}

private struct A2UIActivationModel: LanguageModelV3 {
    let provider = "a2ui-activation-fixture"
    let modelId = "a2ui-activation-fixture"
    let parts: [HanlinChatStructuredPart]
    let log: A2UIActivationModelLog
    let failBeforeContent: Bool
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await log.record(options)
        let values = try parts.map { try $0.providerContent() }
        return .init(stream: AsyncThrowingStream { continuation in
            if failBeforeContent {
                continuation.finish(throwing: HanlinHostError.denied)
                return
            }
            for value in values { continuation.yield(.custom(value)) }
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

private actor A2UIActivationHost: HanlinHostIntegration {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    let captured: HanlinHostContext
    init(_ captured: HanlinHostContext) { self.captured = captured }
    func context(for session: HanlinHostSession) async -> HanlinHostContext { captured }
    func catalog(for context: HanlinHostContext) async -> HanlinHostCatalog {
        .init(revision: .init(1), context: context, tools: [])
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        throw HanlinHostError.denied
    }
    func cancel(_ invocation: HanlinToolInvocationID) async {}
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        throw HanlinHostError.denied
    }
}

@Suite("Original App A2UI catalog activation", .serialized)
@MainActor
struct HanlinA2UIAppCatalogActivationTests {
    private static let model = HanlinModelReference(provider: "a2ui-activation-fixture",
                                                    modelID: "a2ui-activation-fixture")
    private var configuration: HanlinChatModelConfiguration {
        .init(modelID: Self.model.modelID, company: Self.model.provider,
              endpoint: URL(filePath: "/a2ui-activation-fixture"), apiKey: "")
    }

    @Test func exactOptInPreservesLegacyProfilesAndActualCapabilitySchemas() throws {
        let standardHost = try OpenUICatalogs.host(appID: "hanlin")
        let researchHost = try OpenUICatalogs.host(appID: "hanlin", research: true)
        #expect(standardHost.defaultProfile == PresentationReference("hanlin.standard", version: 1))
        #expect(researchHost.defaultProfile == PresentationReference("hanlin.research", version: 1))
        #expect(standardHost.availableProfiles.filter {
            $0.reference == OpenUICatalogs.nativeRichProfileReference
        }.count == 1)
        let session = try identity()
        let selected = try HanlinA2UIAppCatalogSelection.resolve(profile: profile(), session: session)
        #expect(Set(selected.configuration.extensionReferences) == [
            HanlinRichCatalog.reference, HanlinChartCatalog.reference
        ])
        let envelope = try #require(try JSONSerialization.jsonObject(with: selected.capabilityBytes) as? [String: Any])
        let version = try #require(envelope["1.0"] as? [String: Any])
        let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
        #expect(Set(catalogs.compactMap { $0["catalogId"] as? String }) == Set(selected.configuration.catalogIDs))
        #expect((catalogs.first { $0["catalogId"] as? String == HanlinRichCatalog.catalogID }?["components"]
            as? [String: Any])?.keys.sorted() == ["DataTable", "Diff", "Mermaid", "YouTubePreview"])
        #expect((catalogs.first { $0["catalogId"] as? String == HanlinChartCatalog.catalogID }?["components"]
            as? [String: Any])?.keys.sorted() == ["DataChart"])
        #expect(selected.instructions.contains(String(decoding: selected.capabilityBytes, as: UTF8.self)))

        for reference in [nil, PresentationReference("hanlin.standard", version: 1),
                          PresentationReference("hanlin.research", version: 1)] {
            let legacy = try HanlinA2UIAppCatalogSelection.resolve(
                profile: reference.map { profile(reference: $0) }, session: session)
            #expect(legacy.configuration.extensionReferences.isEmpty)
            #expect(legacy.configuration.catalogIDs == HanlinA2UICatalogConfiguration.standard.catalogIDs)
        }
        #expect(throws: (any Error).self) {
            try HanlinA2UIAppCatalogSelection.resolve(
                profile: profile(reference: .init("hanlin.native-rich", version: 99)), session: session)
        }
        #expect(throws: HanlinA2UIAppCatalogSelection.Failure.missingHost) {
            try HanlinA2UIAppCatalogSelection.resolve(profile: profile(), session: nil)
        }
    }

    @Test func motionProfileSerializesOnlyItsInstalledA2UISubset() throws {
        let session = try identity()
        for reference in [OpenUICatalogs.motionProfileReference, OpenUICatalogs.motionV2ProfileReference] {
            let selected = try HanlinA2UIAppCatalogSelection.resolve(
                profile: profile(reference: reference), session: session)
            #expect(selected.reference == reference)
            #expect(Set(selected.configuration.extensionReferences) == [
                HanlinRichCatalog.reference, HanlinChartCatalog.reference
            ])
            let envelope = try #require(try JSONSerialization.jsonObject(with: selected.capabilityBytes) as? [String: Any])
            let version = try #require(envelope["1.0"] as? [String: Any])
            let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
            #expect(Set(catalogs.compactMap { $0["catalogId"] as? String }) == Set(selected.configuration.catalogIDs))
            let components = Set(catalogs.flatMap { ($0["components"] as? [String: Any])?.keys.map { $0 } ?? [] })
            #expect(components.contains("DataTable") && components.contains("DataChart"))
            #expect(!components.contains("MotionStudyCard") && !components.contains("MotionParallaxPhotos"))
            #expect(selected.instructions.contains(String(decoding: selected.capabilityBytes, as: UTF8.self)))
            #expect(selected.instructions.contains("Motion components use the OpenUI catalog."))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func preparationFreezesOriginalConfigurationAndCleanupCannotClearAnotherReference() async throws {
        let identity = try identity(), message = UUID(), uiRun = UUID()
        let reference = HanlinAppAgentRowReference(rowID: message, uiRunID: uiRun, messageID: message)
        let parts = try parts(message: message)
        let session = makeSession(identity: identity, parts: parts)
        let presentation = HanlinA2UIAppPresentation()
        presentation.installed(session: session)
        defer { presentation.invalidated(identity) }
        let chosen = profile()
        try presentation.preparePresentation(session: identity, reference: reference, profile: chosen)
        let instructions = try #require(presentation.modelInstructions)
        try presentation.validateCompleteParts(parts)
        try presentation.preparePresentation(session: identity, reference: reference, profile: chosen)
        #expect(presentation.modelInstructions == instructions)
        var changed = chosen
        changed.presentationProfileID = "hanlin.standard"
        #expect(throws: HanlinA2UIAppPresentation.BindingError.preparationConflict) {
            try presentation.preparePresentation(session: identity, reference: reference, profile: changed)
        }
        let other = HanlinAppAgentRowReference(rowID: message, uiRunID: UUID(), messageID: message)
        presentation.discardPreparedPresentation(session: identity, reference: other)
        #expect(presentation.modelInstructions == instructions)
        presentation.discardPreparedPresentation(session: try self.identity(), reference: reference)
        #expect(presentation.modelInstructions == instructions)
        presentation.discardPreparedPresentation(session: identity, reference: reference)
        try presentation.preparePresentation(session: identity, reference: other, profile: changed)
        #expect(presentation.modelInstructions != instructions)
        #expect(throws: (any Error).self) { try presentation.validateCompleteParts(parts) }
        // Cleanup from the first run cannot erase the second run's actual preparation.
        presentation.discardPreparedPresentation(session: identity, reference: reference)
        #expect(presentation.modelInstructions?.contains(HanlinRichCatalog.catalogID) == false)
        await session.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func originalOwnerSuppliesCapabilitiesBeforeProviderAndReplaysSavedProfile() async throws {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let conversation = ChatRecords(name: "Original A2UI activation", type: "chat")
        conversation.input = "Unsent activation draft"
        context.insert(conversation)
        try context.save()
        let conversationID = try #require(conversation.id), message = UUID(), uiRun = UUID(), scene = UUID()
        let parts = try parts(message: message), log = A2UIActivationModelLog()
        let owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        let presentation = HanlinA2UIAppPresentation()
        owner.presentation = presentation
        let selected = profile()
        let engine = makeEngine(parts: parts, log: log)
        let stream = try await owner.stream(request: .init(conversation: conversation,
            conversationID: conversationID, sceneID: scene, rowID: message, uiRunID: uiRun,
            temporary: false, interaction: nil), modelContext: context, configuration: configuration,
            engineFactory: { engine }, toolAdapter: nil,
            messages: [.init(role: .user, text: "Show the declared rich content")],
            systemPrompt: "Original caller instructions", agentProfile: selected)
        for try await event in stream { try owner.receive(event, uiRunID: uiRun) }
        try owner.producerStreamDrained(uiRunID: uiRun)
        let identity = try #require(owner.session?.identity)
        let admitted = try HanlinA2UIAppCatalogSelection.resolve(profile: selected, session: identity)
        let prompts = await log.systems
        #expect(prompts.count == 1)
        let actualSystem = try #require(prompts.first).joined(separator: "\n")
        #expect(actualSystem.contains("Original caller instructions"))
        #expect(actualSystem.contains(admitted.instructions),
                "The actual provider request must contain the prepared configuration, not just an offered profile.")
        let live = try #require(presentation.projection(uiRunID: uiRun, rowID: message, text: "BeforeAfter"))
        try assertOriginalSurfaces(live, readOnly: false)
        #expect(presentation.liveVoiceText(uiRunID: uiRun, rowID: message) == "BeforeAfter")
        #expect(presentation.liveVoiceText(uiRunID: UUID(), rowID: message) == nil)
        #expect(presentation.liveVoiceText(uiRunID: uiRun, rowID: UUID()) == nil)
        let originalBytes = try #require(conversation.agentSDKRecordData)
        let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: originalBytes)
        let binding = try #require(owner.bindings.first)
        #expect(record.agentProfileSnapshots?[binding.canonicalRunID] == selected)
        let reader = HanlinA2UIAppPresentation()
        try reader.replay(record, bindings: owner.bindings)
        let restored = try #require(reader.projection(uiRunID: uiRun, rowID: message, text: "BeforeAfter"))
        try assertOriginalSurfaces(restored, readOnly: true)
        #expect(reader.liveVoiceText(uiRunID: uiRun, rowID: message) == nil)
        #expect(reader.pendingAction == nil)
        #expect(conversation.agentSDKRecordData == originalBytes && conversation.input == "Unsent activation draft")
        #expect(await log.systems.count == 1, "Replay must never call the provider.")
        await owner.invalidate()
        #expect(presentation.liveVoiceText(uiRunID: uiRun, rowID: message) == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func originalOwnerDrainsNoForwardedEventsBeforeNextProfilePreparation() async throws {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let conversation = ChatRecords(name: "Original zero-binding presentation run", type: "chat")
        context.insert(conversation)
        try context.save()
        let conversationID = try #require(conversation.id), message = UUID(), scene = UUID()
        let plain = try HanlinChatStructuredPart(messageID: message, partID: UUID(), sequence: 0,
                                               payload: .textDelta("Actual provider output"))
        let log = A2UIActivationModelLog(), engine = makeEngine(parts: [plain], log: log)
        let owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        let presentation = HanlinA2UIAppPresentation()
        owner.presentation = presentation
        let profiles = [profile(), profile(reference: .init("hanlin.standard", version: 1))]
        for selected in profiles {
            let uiRun = UUID()
            let stream = try await owner.stream(request: .init(conversation: conversation,
                conversationID: conversationID, sceneID: scene, rowID: message, uiRunID: uiRun,
                temporary: false, interaction: nil), modelContext: context, configuration: configuration,
                engineFactory: { engine }, toolAdapter: nil,
                messages: [.init(role: .user, text: "Finish without a forwarded UI event")],
                systemPrompt: nil, agentProfile: selected)
            // Consume the real producer to completion, deliberately without forwarding
            // a single event into Owner.receive. No canonical row can clear preparation.
            for try await _ in stream { }
            #expect(owner.bindings.isEmpty)
            #expect(presentation.projection(uiRunID: uiRun, rowID: message, text: "") == nil)
            let identity = try #require(owner.session?.identity)
            let admitted = try HanlinA2UIAppCatalogSelection.resolve(profile: selected, session: identity)
            #expect(presentation.modelInstructions == admitted.instructions,
                    "Completed producer delivery must retain preparation until buffered events are drained.")
            try owner.producerStreamDrained(uiRunID: uiRun)
            #expect(presentation.modelInstructions == HanlinMediaCatalog.modelGuidance,
                    "An actual zero-binding drain must release only its matching preparation.")
        }
        let prompts = await log.systems
        #expect(prompts.count == 2)
        #expect(prompts[0].joined(separator: "\n").contains(HanlinRichCatalog.catalogID))
        #expect(!prompts[1].joined(separator: "\n").contains(HanlinRichCatalog.catalogID))
        let saved = try JSONDecoder().decode(HanlinConversationRecord.self,
            from: #require(conversation.agentSDKRecordData))
        #expect(saved.agentProfileSnapshots?.count == 2)
        #expect(Set(saved.agentProfileSnapshots?.values.compactMap(\.presentationProfileID) ?? []) ==
                ["hanlin.native-rich", "hanlin.standard"])
        await owner.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func originalOwnerFailureBeforeForwardedContentReleasesPreparation() async throws {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let conversation = ChatRecords(name: "Original failed zero-binding presentation run", type: "chat")
        context.insert(conversation)
        try context.save()
        let conversationID = try #require(conversation.id), message = UUID(), scene = UUID()
        let log = A2UIActivationModelLog(), owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        let presentation = HanlinA2UIAppPresentation()
        owner.presentation = presentation
        let failingEngine = makeEngine(parts: [], log: log, failBeforeContent: true)
        do {
            let stream = try await owner.stream(request: .init(conversation: conversation,
                conversationID: conversationID, sceneID: scene, rowID: message, uiRunID: UUID(),
                temporary: false, interaction: nil), modelContext: context, configuration: configuration,
                engineFactory: { failingEngine }, toolAdapter: nil,
                messages: [.init(role: .user, text: "Fail before original content")],
                systemPrompt: nil, agentProfile: profile())
            for try await _ in stream { }
            Issue.record("The original provider failure unexpectedly completed.")
        } catch { }
        #expect(await log.systems.count == 1)
        #expect(owner.bindings.isEmpty)
        #expect(presentation.modelInstructions == HanlinMediaCatalog.modelGuidance,
                "Failure must retire the exact preparation even when no row ever bound.")
        // Preserve the original producer/error drain before starting another request.
        await owner.invalidate()
        let nextUIRun = UUID()
        let plain = try HanlinChatStructuredPart(messageID: message, partID: UUID(), sequence: 0,
                                               payload: .textDelta("Recovered original content"))
        let next = makeEngine(parts: [plain], log: log)
        let stream = try await owner.stream(request: .init(conversation: conversation,
            conversationID: conversationID, sceneID: scene, rowID: message, uiRunID: nextUIRun,
            temporary: false, interaction: nil), modelContext: context, configuration: configuration,
            engineFactory: { next }, toolAdapter: nil,
            messages: [.init(role: .user, text: "Use the original standard profile")],
            systemPrompt: nil, agentProfile: profile(reference: .init("hanlin.standard", version: 1)))
        for try await event in stream { try owner.receive(event, uiRunID: nextUIRun) }
        try owner.producerStreamDrained(uiRunID: nextUIRun)
        #expect(await log.systems.count == 2)
        #expect(presentation.modelInstructions == HanlinMediaCatalog.modelGuidance)
        await owner.invalidate()
    }

    @Test(.timeLimit(.minutes(1)))
    func unavailableProfileStopsOriginalOwnerBeforeProviderAndDoesNotPoisonNextPreparation() async throws {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let conversation = ChatRecords(name: "Unavailable exact profile", type: "chat")
        context.insert(conversation)
        try context.save()
        let conversationID = try #require(conversation.id), message = UUID(), scene = UUID()
        let log = A2UIActivationModelLog(), owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        let presentation = HanlinA2UIAppPresentation()
        owner.presentation = presentation
        let engine = makeEngine(parts: try parts(message: message), log: log)
        do {
            _ = try await owner.stream(request: .init(conversation: conversation,
                conversationID: conversationID, sceneID: scene, rowID: message, uiRunID: UUID(),
                temporary: false, interaction: nil), modelContext: context, configuration: configuration,
                engineFactory: { engine }, toolAdapter: nil, messages: [], systemPrompt: nil,
                agentProfile: profile(reference: .init("hanlin.native-rich", version: 99)))
            Issue.record("An unavailable exact configuration reached generation.")
        } catch { }
        #expect(await log.systems.isEmpty)
        let uiRun = UUID()
        let stream = try await owner.stream(request: .init(conversation: conversation,
            conversationID: conversationID, sceneID: scene, rowID: message, uiRunID: uiRun,
            temporary: false, interaction: nil), modelContext: context, configuration: configuration,
            engineFactory: { engine }, toolAdapter: nil, messages: [.init(role: .user, text: "Use the installed profile")],
            systemPrompt: nil, agentProfile: profile())
        for try await event in stream { try owner.receive(event, uiRunID: uiRun) }
        try owner.producerStreamDrained(uiRunID: uiRun)
        #expect(await log.systems.count == 1)
        try assertOriginalSurfaces(try #require(presentation.projection(
            uiRunID: uiRun, rowID: message, text: "BeforeAfter")), readOnly: false)
        await owner.invalidate()
    }

    @Test func savedUnknownVersionPreservesTextAndOriginalIdentitiesWithoutRegisteringActions() throws {
        let identity = try identity(), message = UUID(), canonicalRun = UUID(), uiRun = UUID()
        let reference = HanlinAppAgentRowReference(rowID: message, uiRunID: uiRun, messageID: message)
        let binding = HanlinAppAgentRowBinding(reference: reference, session: identity, canonicalRunID: canonicalRun)
        let parts = try parts(message: message)
        let saved = try record(identity: identity, canonicalRun: canonicalRun, parts: parts,
            profile: profile(reference: .init("hanlin.native-rich", version: 99)))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(saved)
        let reader = HanlinA2UIAppPresentation()
        try reader.replay(saved, bindings: [binding, binding])
        let content = try #require(reader.projection(uiRunID: uiRun, rowID: message, text: "BeforeAfter"))
        #expect(content.runID == canonicalRun && content.messageID == message)
        #expect(content.parts.map(\.id) == [parts[0].partID, parts[1].partID, parts[3].partID, parts[5].partID])
        #expect(content.parts.compactMap { part -> String? in
            if case .markdown(let text) = part.content { return text }
            return nil
        } == ["Before", "After"])
        #expect(content.parts.filter { if case .unavailable = $0.content { return true }; return false }.count == 2)
        #expect(content.parts.allSatisfy { content.surface(for: $0) == nil })
        #expect(reader.pendingAction == nil)
        #expect(try encoder.encode(saved) == bytes)
    }

    @Test(.timeLimit(.minutes(1)))
    func originalToolUsesBoundFrozenProfileAndRejectsModelCatalogSelection() async throws {
        let identity = try identity()
        let chosen = profile(), selected = try HanlinA2UIAppCatalogSelection.resolve(profile: chosen, session: identity)
        let frames = try frames()
        let args = try encoded(["messages": frames.map { String(decoding: $0, as: UTF8.self) }])
        let capability = AssistantCapabilitySession(chatID: identity.conversationID.uuidString,
            isTemporaryChat: true, agentProfile: chosen)
        try capability.bindHostSession(identity)
        let tool = PresentA2UITool()
        let result = await tool.execute(argumentsJSON: args,
            context: .init(localeIdentifier: "he", capabilitySession: capability))
        #expect(result.outcome == .succeeded && result.isStoreEligible)
        #expect(result.embeddedPayload?.officialA2UIMessages(catalogs: selected.configuration) == frames)
        #expect(result.embeddedPayload?.officialA2UIMessages == nil,
                "The source-compatible standard accessor must not silently admit extensions.")
        let legacy = await tool.execute(argumentsJSON: args, context: .init(localeIdentifier: "en"))
        #expect(legacy.outcome == .invalidArguments)
        let unbound = AssistantCapabilitySession(isTemporaryChat: true, agentProfile: chosen)
        let missingHost = await tool.execute(argumentsJSON: args,
            context: .init(localeIdentifier: "en", capabilitySession: unbound))
        #expect(missingHost.outcome == .invalidArguments)
        let injected = try encoded(["messages": frames.map { String(decoding: $0, as: UTF8.self) },
                                    "catalogs": [HanlinRichCatalog.catalogID, HanlinChartCatalog.catalogID]])
        let denied = await tool.execute(argumentsJSON: injected,
            context: .init(localeIdentifier: "en", capabilitySession: capability))
        #expect(denied.outcome == .invalidArguments)
        let rejectedEnvelope = HanlinEmbeddedResultPayload(payload: .array([.data(Data("{".utf8))]),
            metadata: ["a2uiProtocolVersion": "1.0"])
        #expect(rejectedEnvelope.isOfficialA2UIResult,
                "A recognized but rejected envelope must have an explicit unavailable presentation.")
        #expect(rejectedEnvelope.officialA2UIMessages(catalogs: selected.configuration) == nil)
        // The explicit protocol tag owns unavailable presentation independently
        // from version/shape admission. None may enter another result runtime.
        let malformed: [HanlinEmbeddedResultPayload] = [
            .init(payload: nil, metadata: ["a2uiProtocolVersion": "1.0"]),
            .init(payload: .array([]), metadata: ["a2uiProtocolVersion": "1.0"]),
            .init(payload: .array(Array(repeating: .data(frames[0]), count: 65)),
                  metadata: ["a2uiProtocolVersion": "1.0"]),
            .init(payload: .array([.string("not an original data envelope")]),
                  metadata: ["a2uiProtocolVersion": "1.0"]),
            .init(payload: .string("not an envelope array"), metadata: ["a2uiProtocolVersion": "1.0"]),
            .init(payload: .array(frames.map { .data($0) }), metadata: ["a2uiProtocolVersion": "1.1"])
        ]
        for value in malformed {
            #expect(value.isOfficialA2UIResult)
            #expect(value.officialA2UIMessages(catalogs: selected.configuration) == nil)
            #expect(value.officialA2UIMessages == nil)
        }
        let unmarked = HanlinEmbeddedResultPayload(payload: .array(frames.map { .data($0) }))
        #expect(!unmarked.isOfficialA2UIResult,
                "Arbitrary tool payload bytes must not select the official renderer.")
    }

    @Test func toolHistoryUsesSavedConfigurationAndNeverInventsLiveReceipt() throws {
        let identity = try identity(), message = UUID(), canonicalRun = UUID(), uiRun = UUID()
        let binding = HanlinAppAgentRowBinding(
            reference: .init(rowID: message, uiRunID: uiRun, messageID: message),
            session: identity, canonicalRunID: canonicalRun)
        let selected = try HanlinA2UIAppCatalogSelection.resolve(profile: profile(), session: identity)
        let payload = try HanlinEmbeddedResultPayload.officialA2UI(messages: frames(),
            title: "Original rich result", catalogs: selected.configuration)
        let item = AgentTranscriptItem(sequence: 0, kind: .userVisibleToolResult,
            callID: "actual-saved-call", toolName: "present_a2ui", status: .completed,
            visibilityAfterCompletion: .remainInChat, embeddedResultPayload: payload)
        #expect(payload.isOfficialA2UIResult)
        let run = AgentRun(id: uiRun, groupID: UUID(), status: .completed, transcriptItems: [item])
        let reader = HanlinA2UIAppPresentation()
        try reader.replay(try record(identity: identity, canonicalRun: canonicalRun, parts: [], profile: profile()),
                          bindings: [binding])
        reader.synchronizeTools(run, isLive: true)
        #expect(reader.toolSource == nil, "Saved bytes are not an original live Host receipt.")
        reader.synchronizeTools(run, isLive: false)
        let projection = try #require(reader.toolSource?.projection(runID: uiRun, resultID: item.id, callID: item.callID))
        #expect(projection.isReadOnly && projection.isReceivingFinished)
        #expect(projection.surfaceIDs.sorted() == ["chart", "rich"])
        #expect(projection.key.callID == "actual-saved-call" && projection.key.resultID == item.id)
        #expect(reader.pendingAction == nil)

        let unavailable = HanlinA2UIAppPresentation()
        try unavailable.replay(try record(identity: identity, canonicalRun: canonicalRun, parts: [],
            profile: profile(reference: .init("hanlin.native-rich", version: 99))), bindings: [binding])
        unavailable.synchronizeTools(run, isLive: false)
        #expect(unavailable.toolSource?.projection(runID: uiRun, resultID: item.id, callID: item.callID) == nil)
        #expect(unavailable.pendingAction == nil)
    }

    private func profile(reference: PresentationReference = OpenUICatalogs.nativeRichProfileReference) -> HanlinAgentProfile {
        .init(name: "Original native rich fixture", model: Self.model,
              presentationProfileID: reference.id, presentationProfileVersion: reference.version)
    }

    private func identity() throws -> HanlinHostSession {
        .init(conversationID: UUID(), context: .init(
            namespace: try .init(app: "hanlin", account: "fixture", workspace: "fixture", space: "fixture"),
            sceneID: UUID(), generation: UUID()))
    }

    private func makeEngine(parts: [HanlinChatStructuredPart],
                            log: A2UIActivationModelLog = .init(),
                            failBeforeContent: Bool = false) -> HanlinAISDKAgentEngine {
        .init(configuration: configuration,
              model: .v3(A2UIActivationModel(parts: parts, log: log, failBeforeContent: failBeforeContent)),
              descriptor: .init(kind: .openAICompatible, modelID: Self.model.modelID,
                baseURL: URL(filePath: "/a2ui-activation-fixture"),
                structuredPartChannel: HanlinChatStructuredPart.channel))
    }

    private func makeSession(identity: HanlinHostSession, parts: [HanlinChatStructuredPart]) -> HanlinAgentSession {
        .init(identity: identity, host: A2UIActivationHost(identity.context),
              engine: makeEngine(parts: parts), store: HanlinInMemoryConversationStore())
    }

    private func parts(message: UUID) throws -> [HanlinChatStructuredPart] {
        let frames = try frames(), rich = UUID(), chart = UUID()
        var result = [try HanlinChatStructuredPart(messageID: message, partID: UUID(), sequence: 0,
                                                  payload: .textDelta("Before"))]
        for (index, frame) in frames.enumerated() {
            result.append(try .init(messageID: message, partID: index < 2 ? rich : chart,
                sequence: UInt64(index + 1), payload: .a2uiMessage(protocolVersion: "1.0", json: frame)))
        }
        result.append(try .init(messageID: message, partID: UUID(), sequence: 5, payload: .textDelta("After")))
        return result
    }

    private func frames() throws -> [Data] {
        let objects: [[String: Any]] = [
            ["version": "1.0", "createSurface": ["surfaceId": "rich", "catalogId": HanlinRichCatalog.catalogID]],
            ["version": "1.0", "updateComponents": ["surfaceId": "rich", "components": [
                ["id": "root", "component": "Mermaid", "source": "flowchart TD\n A[Source] --> B[Result]"]
            ]]],
            ["version": "1.0", "createSurface": ["surfaceId": "chart", "catalogId": HanlinChartCatalog.catalogID]],
            ["version": "1.0", "updateComponents": ["surfaceId": "chart", "components": [
                ["id": "root", "component": "DataChart", "kind": "bar", "points": [
                    ["id": "original-point", "seriesID": "original-series", "seriesLabel": "Original series",
                     "label": "Original label", "value": 7]
                ]]
            ]]]
        ]
        return try objects.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
    }

    private func encoded(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }

    private func record(identity: HanlinHostSession, canonicalRun: UUID, parts: [HanlinChatStructuredPart],
                        profile: HanlinAgentProfile) throws -> HanlinConversationRecord {
        let value = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: identity.conversationID, revision: 0,
            entries: parts.enumerated().map { index, part in
                .init(runID: canonicalRun, step: 0, sequence: UInt64(index),
                      payload: .structuredPart(part, context: identity.context))
            }, agentProfileSnapshots: [canonicalRun: profile])
        try value.validate()
        return value
    }

    private func assertOriginalSurfaces(_ content: HanlinChatContentProjection, readOnly: Bool) throws {
        let surfaces = content.parts.compactMap { content.surface(for: $0) }
        #expect(surfaces.count == 2)
        #expect(surfaces.allSatisfy { $0.isReadOnly == readOnly })
        #expect(surfaces.allSatisfy { $0.isReceivingFinished })
        let rich = try #require(surfaces.first { $0.surfaceIDs == ["rich"] }?.surface("rich")?.rootNode)
        let chart = try #require(surfaces.first { $0.surfaceIDs == ["chart"] }?.surface("chart")?.rootNode)
        #expect(rich.id == "root" && rich.string(for: "source") == "flowchart TD\n A[Source] --> B[Result]")
        #expect(chart.id == "root" && chart.string(for: "kind") == "bar")
    }
}
#endif
