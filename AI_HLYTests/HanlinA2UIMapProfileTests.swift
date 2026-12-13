#if HANLIN_A2UI_POC && canImport(UIKit) && canImport(MapKit)
import A2UICore
import AISDKProvider
import Foundation
import HanlinAgentActivityCore
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import SwiftData
import Testing
@testable import AI_Hanlin
@testable import HanlinA2UI

private actor A2UIMapProfileModelLog {
    private(set) var systems: [[String]] = []
    func record(_ options: LanguageModelV3CallOptions) {
        systems.append(options.prompt.compactMap {
            if case .system(let text, _) = $0 { return text }
            return nil
        })
    }
}

/// Deterministic input fixture for the ORIGINAL Owner/Session/AISDK path.
/// This is not a provider implementation or live-provider acceptance.
private struct A2UIMapProfileModel: LanguageModelV3 {
    let provider = "a2ui-map-profile-fixture"
    let modelId = "a2ui-map-profile-fixture"
    let parts: [HanlinChatStructuredPart]
    let log: A2UIMapProfileModelLog
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await log.record(options)
        let values = try parts.map { try $0.providerContent() }
        return .init(stream: AsyncThrowingStream { continuation in
            for value in values { continuation.yield(.custom(value)) }
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

@Suite("Original App immutable A2UI map profile", .serialized)
@MainActor
struct HanlinA2UIMapProfileTests {
    private static let model = HanlinModelReference(
        provider: "a2ui-map-profile-fixture", modelID: "a2ui-map-profile-fixture")

    @Test func explicitVersionTwoPreservesPublishedOneAndLegacyCapabilityBytes() throws {
        let host = try OpenUICatalogs.host(appID: "hanlin")
        let research = try OpenUICatalogs.host(appID: "hanlin", research: true)
        #expect(host.defaultProfile == PresentationReference("hanlin.standard", version: 1))
        #expect(research.defaultProfile == PresentationReference("hanlin.research", version: 1))
        #expect(OpenUICatalogs.nativeRichProfileReference == .init("hanlin.native-rich", version: 1))
        #expect(OpenUICatalogs.nativeRichMapsProfileReference == .init("hanlin.native-rich", version: 2))
        #expect(host.availableProfiles.filter { $0.reference == OpenUICatalogs.nativeRichProfileReference }.count == 1)
        #expect(host.availableProfiles.filter { $0.reference == OpenUICatalogs.nativeRichMapsProfileReference }.count == 1)
        let identity = try identity()
        let one = try HanlinA2UIAppCatalogSelection.resolve(
            profile: profile(reference: OpenUICatalogs.nativeRichProfileReference), session: identity)
        let original = try HanlinA2UICatalogConfiguration(extensions: [
            HanlinRichCatalog.makeExtension(), HanlinChartCatalog.makeExtension()
        ])
        let originalBytes = try original.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        #expect(one.capabilityBytes == originalBytes)
        #expect(!one.configuration.catalogIDs.contains(HanlinMapCatalog.catalogID))
        #expect(!one.instructions.contains(HanlinMapCatalog.modelGuidance))

        let two = try HanlinA2UIAppCatalogSelection.resolve(profile: profile(), session: identity)
        #expect(Set(two.configuration.extensionReferences) == [
            HanlinRichCatalog.reference, HanlinChartCatalog.reference, HanlinMapCatalog.reference
        ])
        #expect(two.instructions.contains(HanlinMapCatalog.modelGuidance))
        #expect(two.instructions.contains(String(decoding: two.capabilityBytes, as: UTF8.self)))
        let envelope = try #require(try JSONSerialization.jsonObject(with: two.capabilityBytes) as? [String: Any])
        let version = try #require(envelope["1.0"] as? [String: Any])
        let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
        let map = try #require(catalogs.first { $0["catalogId"] as? String == HanlinMapCatalog.catalogID })
        #expect((map["components"] as? [String: Any])?.keys.sorted() == ["Map"])
        let twoReference = try #require(two.reference)
        let resolved = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: twoReference))
        #expect(resolved.profile.reference == OpenUICatalogs.nativeRichMapsProfileReference)

        let standardBytes = try HanlinA2UICatalogConfiguration.standard
            .rendererCapabilitiesJSON(includeInlineCatalogs: true)
        for reference in [nil, PresentationReference("hanlin.standard", version: 1),
                          PresentationReference("hanlin.research", version: 1)] {
            let selection = try HanlinA2UIAppCatalogSelection.resolve(
                profile: reference.map { profile(reference: $0) }, session: identity)
            #expect(selection.capabilityBytes == standardBytes)
            #expect(selection.configuration.extensionReferences.isEmpty)
        }
        #expect(throws: (any Error).self) {
            try HanlinA2UIAppCatalogSelection.resolve(
                profile: profile(reference: .init("hanlin.native-rich", version: 99)), session: identity)
        }
        #expect(throws: HanlinA2UIAppCatalogSelection.Failure.missingHost) {
            try HanlinA2UIAppCatalogSelection.resolve(profile: profile(), session: nil)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalOwnerPreparesMapsBeforeProviderAndReplaysTheExactSavedProfile() async throws {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let conversation = ChatRecords(name: "Original immutable map profile", type: "chat")
        conversation.input = "Unsent map draft / טיוטה"
        context.insert(conversation)
        try context.save()
        let conversationID = try #require(conversation.id), message = UUID(), uiRun = UUID()
        let parts = try parts(message: message)
        let log = A2UIMapProfileModelLog(), owner = HanlinAppAgentSessionOwner()
        defer { owner.cancel() }
        let presentation = HanlinA2UIAppPresentation()
        owner.presentation = presentation
        let chosen = profile(), engine = makeEngine(parts: parts, log: log)
        let stream = try await owner.stream(request: .init(conversation: conversation,
            conversationID: conversationID, sceneID: UUID(), rowID: message, uiRunID: uiRun,
            temporary: false, interaction: nil), modelContext: context, configuration: configuration,
            engineFactory: { engine }, toolAdapter: nil,
            messages: [.init(role: .user, text: "Show the supplied source map")],
            systemPrompt: "Original map caller", agentProfile: chosen)
        for try await event in stream { try owner.receive(event, uiRunID: uiRun) }
        try owner.producerStreamDrained(uiRunID: uiRun)
        let identity = try #require(owner.session?.identity)
        let selected = try HanlinA2UIAppCatalogSelection.resolve(profile: chosen, session: identity)
        let systems = await log.systems
        #expect(systems.count == 1)
        let prompt = try #require(systems.first).joined(separator: "\n")
        #expect(prompt.contains("Original map caller") && prompt.contains(selected.instructions),
                "The actual original provider request must see the prepared exact Map configuration.")
        let live = try #require(presentation.projection(uiRunID: uiRun, rowID: message, text: "BeforeAfter"))
        try assertMap(live, readOnly: false)
        let originalBytes = try #require(conversation.agentSDKRecordData)
        let saved = try JSONDecoder().decode(HanlinConversationRecord.self, from: originalBytes)
        let binding = try #require(owner.bindings.first)
        #expect(saved.agentProfileSnapshots?[binding.canonicalRunID] == chosen)
        let reader = HanlinA2UIAppPresentation()
        try reader.replay(saved, bindings: owner.bindings)
        let restored = try #require(reader.projection(uiRunID: uiRun, rowID: message, text: "BeforeAfter"))
        try assertMap(restored, readOnly: true)
        #expect(reader.pendingAction == nil)
        #expect(await log.systems.count == 1)
        #expect(conversation.agentSDKRecordData == originalBytes)
        #expect(conversation.input == "Unsent map draft / טיוטה")
        await owner.invalidate()
    }

    @Test func oldAndUnknownSavedProfilesCannotAcquireNewlyInstalledMaps() throws {
        let identity = try identity(), message = UUID(), canonicalRun = UUID(), uiRun = UUID()
        let binding = HanlinAppAgentRowBinding(
            reference: .init(rowID: message, uiRunID: uiRun, messageID: message),
            session: identity, canonicalRunID: canonicalRun)
        let parts = try parts(message: message)
        for reference in [OpenUICatalogs.nativeRichProfileReference,
                          PresentationReference("hanlin.standard", version: 1),
                          PresentationReference("hanlin.native-rich", version: 99)] {
            let saved = try record(identity: identity, canonicalRun: canonicalRun,
                                   parts: parts, profile: profile(reference: reference))
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let before = try encoder.encode(saved)
            let reader = HanlinA2UIAppPresentation()
            try reader.replay(saved, bindings: [binding])
            let restored = try #require(reader.projection(uiRunID: uiRun, rowID: message, text: "BeforeAfter"))
            #expect(restored.runID == canonicalRun && restored.messageID == message)
            #expect(restored.parts.map(\.id) == [parts[0].partID, parts[1].partID, parts[4].partID])
            #expect(restored.parts.compactMap { part -> String? in
                if case .markdown(let text) = part.content { return text }
                return nil
            } == ["Before", "After"])
            #expect(restored.parts.filter {
                if case .unavailable = $0.content { return true }; return false
            }.count == 1)
            #expect(restored.parts.allSatisfy { restored.surface(for: $0) == nil })
            #expect(reader.pendingAction == nil)
            let after = try encoder.encode(saved)
            #expect(after == before)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalToolAndHistoryUseMapsProfileWithoutInventingLiveReceipt() async throws {
        let identity = try identity(), chosen = profile()
        let selected = try HanlinA2UIAppCatalogSelection.resolve(profile: chosen, session: identity)
        let frames = try frames()
        let args = try encoded(["messages": frames.map { String(decoding: $0, as: UTF8.self) }])
        let capability = AssistantCapabilitySession(chatID: identity.conversationID.uuidString,
            isTemporaryChat: true, agentProfile: chosen)
        try capability.bindHostSession(identity)
        let tool = PresentA2UITool()
        let result = await tool.execute(argumentsJSON: args,
            context: .init(localeIdentifier: "he", capabilitySession: capability))
        #expect(result.outcome == .succeeded && result.isStoreEligible)
        let payload = try #require(result.embeddedPayload)
        #expect(payload.officialA2UIMessages(catalogs: selected.configuration) == frames)
        #expect(payload.officialA2UIMessages == nil)
        let old = AssistantCapabilitySession(isTemporaryChat: true,
            agentProfile: profile(reference: OpenUICatalogs.nativeRichProfileReference))
        try old.bindHostSession(identity)
        let denied = await tool.execute(argumentsJSON: args,
            context: .init(localeIdentifier: "en", capabilitySession: old))
        #expect(denied.outcome == .invalidArguments,
                "An existing saved profile cannot activate Maps because the view is installed.")
        let injected = await tool.execute(argumentsJSON: try encoded([
            "messages": frames.map { String(decoding: $0, as: UTF8.self) },
            "catalogs": [HanlinMapCatalog.catalogID]
        ]), context: .init(localeIdentifier: "en", capabilitySession: capability))
        #expect(injected.outcome == .invalidArguments)

        let message = UUID(), canonicalRun = UUID(), uiRun = UUID()
        let binding = HanlinAppAgentRowBinding(
            reference: .init(rowID: message, uiRunID: uiRun, messageID: message),
            session: identity, canonicalRunID: canonicalRun)
        let item = AgentTranscriptItem(sequence: 0, kind: .userVisibleToolResult,
            callID: "saved-map-call", toolName: "present_a2ui", status: .completed,
            visibilityAfterCompletion: .remainInChat, embeddedResultPayload: payload)
        let run = AgentRun(id: uiRun, groupID: UUID(), status: .completed, transcriptItems: [item])
        let reader = HanlinA2UIAppPresentation()
        try reader.replay(try record(identity: identity, canonicalRun: canonicalRun,
                                     parts: [], profile: chosen), bindings: [binding])
        reader.synchronizeTools(run, isLive: true)
        #expect(reader.toolSource == nil)
        reader.synchronizeTools(run, isLive: false)
        let projection = try #require(reader.toolSource?.projection(
            runID: uiRun, resultID: item.id, callID: item.callID))
        #expect(projection.isReadOnly && projection.isReceivingFinished)
        #expect(projection.surfaceIDs == ["map"])
        let node = try #require(projection.surface("map")?.rootNode)
        #expect(HanlinA2UIMapContent(node: node)?.map.points.map(\.id) == ["source-point"])
        #expect(projection.key.callID == "saved-map-call" && projection.key.resultID == item.id)
        #expect(reader.pendingAction == nil)
    }

    private var configuration: HanlinChatModelConfiguration {
        .init(modelID: Self.model.modelID, company: Self.model.provider,
              endpoint: URL(filePath: "/a2ui-map-profile-fixture"), apiKey: "")
    }

    private func makeEngine(parts: [HanlinChatStructuredPart], log: A2UIMapProfileModelLog) -> HanlinAISDKAgentEngine {
        .init(configuration: configuration, model: .v3(A2UIMapProfileModel(parts: parts, log: log)),
              descriptor: .init(kind: .openAICompatible, modelID: Self.model.modelID,
                baseURL: URL(filePath: "/a2ui-map-profile-fixture"),
                structuredPartChannel: HanlinChatStructuredPart.channel))
    }

    private func profile(reference: PresentationReference = OpenUICatalogs.nativeRichMapsProfileReference) -> HanlinAgentProfile {
        .init(name: "Original immutable Map profile", model: Self.model,
              presentationProfileID: reference.id, presentationProfileVersion: reference.version)
    }

    private func identity() throws -> HanlinHostSession {
        .init(conversationID: UUID(), context: .init(
            namespace: try .init(app: "hanlin", account: "fixture", workspace: "fixture", space: "fixture"),
            sceneID: UUID(), generation: UUID()))
    }

    private func frames() throws -> [Data] {
        let objects: [[String: Any]] = [
            ["version": "1.0", "createSurface": [
                "surfaceId": "map", "catalogId": HanlinMapCatalog.catalogID]],
            ["version": "1.0", "updateDataModel": [
                "surfaceId": "map", "path": "/", "value": ["selected": NSNull()]]],
            ["version": "1.0", "updateComponents": [
                "surfaceId": "map", "components": [
                    ["id": "root", "component": "Map", "selectedId": ["@path": "/selected"],
                     "points": [["id": "source-point", "name": "Actual source / מקור",
                                 "latitude": 31.778, "longitude": 35.235]],
                     "routes": [["id": "source-route", "distance": 0,
                                 "geometry": [["latitude": 31.778, "longitude": 35.235],
                                              ["latitude": 31.779, "longitude": 35.236]]]]]
                ]
            ]]
        ]
        return try objects.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
    }

    private func parts(message: UUID) throws -> [HanlinChatStructuredPart] {
        let map = UUID()
        var result = [try HanlinChatStructuredPart(messageID: message, partID: UUID(), sequence: 0,
                                                  payload: .textDelta("Before"))]
        for (index, frame) in try frames().enumerated() {
            result.append(try .init(messageID: message, partID: map, sequence: UInt64(index + 1),
                                   payload: .a2uiMessage(protocolVersion: "1.0", json: frame)))
        }
        result.append(try .init(messageID: message, partID: UUID(), sequence: 4, payload: .textDelta("After")))
        return result
    }

    private func encoded(_ value: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }

    private func record(identity: HanlinHostSession, canonicalRun: UUID,
                        parts: [HanlinChatStructuredPart], profile: HanlinAgentProfile) throws -> HanlinConversationRecord {
        let value = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: identity.conversationID, revision: 0,
            entries: parts.enumerated().map { index, part in
                .init(runID: canonicalRun, step: 0, sequence: UInt64(index),
                      payload: .structuredPart(part, context: identity.context))
            }, agentProfileSnapshots: [canonicalRun: profile])
        try value.validate()
        return value
    }

    private func assertMap(_ content: HanlinChatContentProjection, readOnly: Bool) throws {
        let surfaces = content.parts.compactMap { content.surface(for: $0) }
        #expect(surfaces.count == 1)
        let surface = try #require(surfaces.first)
        #expect(surface.isReadOnly == readOnly && surface.isReceivingFinished)
        #expect(surface.surfaceIDs == ["map"])
        let node = try #require(surface.surface("map")?.rootNode)
        let map = try #require(HanlinA2UIMapContent(node: node))
        #expect(map.map.points.map(\.id) == ["source-point"])
        let point = try #require(map.map.points.first)
        let route = try #require(map.map.routes.first)
        #expect(point.coordinate.latitude == 31.778)
        #expect(route.geometry?.count == 2 && route.distance == 0)
        #expect(map.selectionPath == "/selected" && map.selectedId == nil)
    }
}
#endif
