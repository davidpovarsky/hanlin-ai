import AISDKProvider
import Foundation
import HanlinAgentActivityCore
import HanlinChatCore
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite @MainActor
struct HanlinAgentChildPersistenceTests {
    private func database() throws -> ModelContainer {
        try ModelContainer(for: ChatRecords.self, AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
    private func namespace(_ id: UUID) throws -> HanlinConversationNamespace {
        try .init(app: "hanlin", account: "local-personal-library", workspace: "swiftdata", space: id.uuidString)
    }

    @Test func independentChildrenUseOneOriginalRowAndIndependentCAS() async throws {
        let container = try database(), context = container.mainContext
        let row = ChatRecords(name: "Original", type: "chat"), owner = try #require(row.id)
        context.insert(row); try context.save()
        let namespace = try namespace(owner), firstID = UUID(), secondID = UUID()
        let first = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: firstID)
        let second = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: secondID)
        let firstRecord = HanlinConversationRecord(namespace: namespace, conversationID: firstID, revision: 0, draft: "first")
        let secondRecord = HanlinConversationRecord(namespace: namespace, conversationID: secondID, revision: 0, draft: "second")
        async let saveFirst: Void = first.save(firstRecord, replacing: nil)
        async let saveSecond: Void = second.save(secondRecord, replacing: nil)
        try await saveFirst; try await saveSecond
        #expect(try await first.load(firstID, namespace: namespace) == firstRecord)
        #expect(try await second.load(secondID, namespace: namespace) == secondRecord)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
        #expect(row.agentSDKRecordData == nil && row.messages?.isEmpty != false)
        do { try await first.save(firstRecord, replacing: nil); Issue.record("Duplicate child create overwrote a receipt.") }
        catch { #expect(error as? HanlinHostError == .storeConflict) }
        let reopened = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: secondID)
        #expect(try await reopened.load(secondID, namespace: namespace) == secondRecord)
    }

    @Test(arguments: [false, true])
    func historyClearRevokesChildrenBeforeAndAfterTheirFirstWrite(hadRecord: Bool) async throws {
        let container = try database(), context = container.mainContext
        let row = ChatRecords(name: "Original", type: "chat"), owner = try #require(row.id), childID = UUID()
        context.insert(row); try context.save()
        let namespace = try namespace(owner)
        let parent = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false)
        let child = HanlinAppConversationStore(context: context, conversation: row, namespace: namespace,
            conversationID: owner, temporary: false, childConversationID: childID)
        if hadRecord {
            try await child.save(.init(namespace: namespace, conversationID: childID, revision: 0), replacing: nil)
        }
        let old = try await child.load(childID, namespace: namespace)
        _ = try parent.clearHistory(replacementText: "Cleared")
        do {
            try await child.save(.init(namespace: namespace, conversationID: childID,
                revision: old.map { $0.revision + 1 } ?? 0, draft: "Must not return"), replacing: old?.revision)
            Issue.record("A child resurrected cleared history.")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(row.agentChildSDKRecordsData == nil)
        #expect(row.messages?.count == 1 && row.messages?.first?.text == "Cleared")
    }

    @Test func firstProfileSaveIsRevisionOneAndRestoringCreatesANewRevision() throws {
        let container = try database(), context = container.mainContext
        let id = UUID()
        let row = AllModels(id: id, name: "base_agent_" + id.uuidString, displayName: "First", identity: "agent", position: nil, company: "fixture")
        var profile = HanlinAgentProfile(id: id, name: "First", model: .init(provider: "fixture", modelID: "base"))
        try row.setAgentProfile(profile)
        context.insert(row); try context.save()
        #expect(try row.agentProfileSnapshot()?.revision == 1)
        profile.name = "Second"
        try row.setAgentProfile(profile); try context.save()
        #expect(try row.agentProfileSnapshot()?.revision == 2)
        #expect(row.agentProfileHistory.first?.name == "First")
        try row.restoreAgentProfile(revision: 1); try context.save()
        #expect(try row.agentProfileSnapshot()?.revision == 3)
        #expect(try row.agentProfileSnapshot()?.name == "First")
        #expect(row.agentProfileHistory.map(\.revision) == [1, 2])
    }

    @Test func executableSchemaValidationPrecedesAnyOriginalProfileMutation() throws {
        let id = UUID()
        let row = AllModels(id: id, name: "base_agent_" + id.uuidString, displayName: "Original", identity: "agent", position: nil, company: "fixture")
        var profile = HanlinAgentProfile(id: id, name: "Original", model: .init(provider: "fixture", modelID: "base"))
        try row.setAgentProfile(profile)
        let original = row.agentProfileJSON
        profile.name = "Invalid schema"
        profile.toolExports = [.init(id: "action", title: "Action", inputSchema: .object([
            "type": .string("object"), "properties": .string("must be an object")
        ]))]
        #expect(throws: (any Error).self) { try row.setAgentProfile(profile) }
        #expect(row.agentProfileJSON == original && row.displayName == "Original")
    }
}

private actor AgentExportProviderObservations {
    private(set) var prompts: [[LanguageModelV3Message]] = []
    private(set) var toolCounts: [Int] = []

    func record(_ options: LanguageModelV3CallOptions) {
        prompts.append(options.prompt)
        toolCounts.append(options.tools?.count ?? 0)
    }
}

/// Controlled provider bytes enter the original engine. This fixture is not a live provider.
private struct AgentExportContractModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "agent-export-contract"
    let answer: String
    let observations: AgentExportProviderObservations

    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }

    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await observations.record(options)
        return .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.textStart(id: "answer", providerMetadata: nil))
            continuation.yield(.textDelta(id: "answer", delta: answer, providerMetadata: nil))
            continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
            continuation.yield(.finish(finishReason: .init(unified: .stop),
                usage: .init(inputTokens: .init(total: 11), outputTokens: .init(total: 3)),
                providerMetadata: nil))
            continuation.finish()
        })
    }
}

@MainActor private final class AgentExportActivityRecorder {
    var accumulator: AgentEventAccumulator
    init(ownerRunID: UUID) {
        accumulator = .init(run: .init(id: ownerRunID, groupID: UUID()))
    }
    func receive(_ event: AgentEvent) { accumulator.apply(event) }
}

extension HanlinAgentChildPersistenceTests {
    @Test(.timeLimit(.minutes(1)), arguments: [true, false])
    func exportedActionOutputContractPreservesActualChildReceiptAndHistory(invalidOutput: Bool) async throws {
        let container = try database(), context = container.mainContext
        let conversation = ChatRecords(name: "Original export conversation", type: "chat")
        let conversationID = try #require(conversation.id), profileID = UUID()
        let model = HanlinModelReference(provider: "fixture", modelID: "agent-export-contract")
        let action = HanlinAgentToolExport(id: "count", title: "Count items",
            inputSchema: .object(["type": .string("object"), "properties": .object([:]),
                                  "additionalProperties": .bool(false)]),
            outputSchema: .object(["type": .string("object"),
                "properties": .object(["count": .object(["type": .string("integer")])]),
                "required": .array([.string("count")]), "additionalProperties": .bool(false)]))
        let profile = HanlinAgentProfile(id: profileID, name: "Counter", model: model,
            defaultToolExposure: .disabled, freeAPIAccess: false, toolExports: [action])
        let profileRow = AllModels(id: profileID, name: "base_agent_" + profileID.uuidString,
            displayName: profile.name, identity: "agent", position: nil, company: model.provider)
        try profileRow.setAgentProfile(profile)
        context.insert(conversation); context.insert(profileRow); try context.save()

        let namespace = try namespace(conversationID)
        let parent = HanlinHostSession(conversationID: conversationID,
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let parentProfile = HanlinAgentProfile(name: "Caller", model: model,
            defaultToolExposure: .disabled, freeAPIAccess: false)
        let parentRunID = UUID(), uiRunID = UUID(), callID = "original-export-call"
        let answer = invalidOutput ? #"{"count":"wrong type"}"# : #"{"count":7}"#
        let observations = AgentExportProviderObservations()
        let recorder = AgentExportActivityRecorder(ownerRunID: uiRunID)
        let projection = HanlinAgentDelegationActivityProjection(ownerRunID: uiRunID, eventSink: recorder.receive)
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: parentRunID,
            parentProfile: parentProfile, authorizedToolAgentIDs: [profile.id]) { request in
            let identity = HanlinHostSession(conversationID: request.id,
                context: .init(namespace: namespace, sceneID: parent.context.sceneID, generation: UUID()))
            let childStore = HanlinAppConversationStore(context: context, conversation: conversation,
                namespace: namespace, conversationID: conversationID, temporary: false,
                childConversationID: identity.conversationID)
            let host = HanlinAppHostIntegration(identity: identity, store: childStore, isCurrent: { true })
            let configuration = HanlinChatModelConfiguration(modelID: model.modelID,
                endpoint: URL(filePath: "/fixture"), apiKey: "")
            let engine = HanlinAISDKAgentEngine(configuration: configuration,
                model: .v3(AgentExportContractModel(answer: answer, observations: observations)))
            return HanlinAgentSession(identity: identity, host: host, engine: engine,
                store: childStore, capabilities: host, interactions: host)
        }
        coordinator.onEvent = { projection.receive($0) }
        let resultDirectory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: resultDirectory) }
        let capabilities = AssistantCapabilitySession(id: uiRunID, chatID: conversationID.uuidString,
            isTemporaryChat: true, resultStore: ToolResultStore(directory: resultDirectory),
            agentProfile: parentProfile, availableAgentProfiles: [profile])
        capabilities.delegateAgents = { try await coordinator.runTeam($0) }
        let alias = HanlinAgentAssistantToolExports.toolName(profileID: profileID, actionID: action.id)
        let tool = try #require(HanlinAgentAssistantToolExports.tools(profiles: [profile]).first { $0.name == alias })
        let result = await tool.execute(argumentsJSON: "{}", context: .init(localeIdentifier: "en",
            modelContext: context, toolCallID: callID, chatID: conversationID.uuidString,
            capabilitySession: capabilities))

        #expect(coordinator.results.count == 1 && coordinator.runningDelegationIDs.isEmpty)
        #expect(await observations.prompts.count == 1)
        #expect(await observations.toolCounts == [0])
        let child = try #require(coordinator.results.values.first)
        let childIdentity = try #require(child.session), childRunID = try #require(child.runID)
        #expect(child.outcome == (invalidOutput ? .failed : .completed))
        #expect(result.outcome == (invalidOutput ? .failed : .succeeded))
        #expect(child.text == answer && child.parentToolCallID == callID)
        #expect(child.usage?.inputTokens == 11 && child.usage?.outputTokens == 3)
        #expect(childIdentity.id != parent.id && childIdentity.conversationID != conversationID)
        #expect(result.isStoreEligible && result.fullResultMIMEType == "application/json")
        let receiptText = try #require(result.fullResultPayload)
        let receipt = try HanlinJSONValue.decodeCanonicalJSON(Data(receiptText.utf8))
        #expect(receipt == child.receiptPayload)
        #expect(result.uiBlocks.count == 1 && result.uiBlocks.first?.title == action.title)
        if invalidOutput {
            #expect(child.error?.contains("output did not satisfy") == true)
            #expect(result.modelText == receiptText)
            #expect(result.uiBlocks.first?.body == child.error)
        } else {
            #expect(child.error == nil)
            #expect(result.modelText == answer && result.uiBlocks.first?.body == answer)
        }
        let activity = try #require(recorder.accumulator.run.delegations.first)
        #expect(activity.status == (invalidOutput ? .failed : .completed))
        #expect(activity.sessionID == childIdentity.id && activity.run?.id == childRunID)
        #expect(activity.resultText == answer && activity.parentToolCallID == callID)
        #expect(activity.run?.status == (invalidOutput ? .failed : .completed))

        let reopened = HanlinAppConversationStore(context: context, conversation: conversation,
            namespace: namespace, conversationID: conversationID, temporary: false,
            childConversationID: childIdentity.conversationID)
        let record = try #require(await reopened.load(childIdentity.conversationID, namespace: namespace))
        try record.validate()
        #expect(record.agentProfileSnapshots?[childRunID] == profile)
        #expect(record.entries.contains { entry in
            guard entry.runID == childRunID, case .finished = entry.payload else { return false }
            return true
        })
        #expect(record.entries.compactMap { entry -> String? in
            guard entry.runID == childRunID, case .text(let text) = entry.payload else { return nil }
            return text
        }.joined() == answer)
        #expect(try context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
        #expect(conversation.agentSDKRecordData == nil && conversation.messages?.isEmpty != false)
        #expect(try profileRow.agentProfileSnapshot() == profile)
    }
}
