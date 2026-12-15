import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Embedded result canonical source identity")
struct HanlinEmbeddedResultSourceIdentityTests {
    private func invocation(session: HanlinHostSession? = nil, callID: String = "original-call",
                            runID: UUID = UUID(), step: Int = 0) throws -> HanlinHostInvocation {
        let original = try session ?? HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: .init(app: "embedded-source-tests", account: "account", workspace: "workspace", space: "space"),
            sceneID: UUID(), generation: UUID()))
        let request = HanlinToolInvocationRequest(
            id: try .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: .init(providerInstanceID: try .init(validating: "hanlin.host"),
                localToolID: try .init(validating: "embedded_fixture")),
            aliasUsed: "embedded_fixture", descriptorRevision: try .init(1), routingTableRevision: .init(1),
            arguments: .object([:]), origin: .assistantModel, limits: try .init())
        return .init(request: request, session: original, runID: runID, step: step,
            providerCallID: callID, writeGuarantee: .readOnly,
            originalArgumentsJSON: Data("{}".utf8), resultID: UUID())
    }

    private func call(_ invocation: HanlinHostInvocation) -> HanlinHostCallIdentity {
        .init(session: invocation.session, runID: invocation.runID, step: invocation.step,
            providerCallID: invocation.providerCallID, invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID)
    }

    @Test func oldHistoryAndNewSourceRoundTripKeepTheirOriginalPresentationID() throws {
        let uiID = UUID(), sourceID = UUID()
        let item = AgentTranscriptItem(id: uiID, sequence: 8, kind: .userVisibleToolResult,
            callID: "call", status: .completed, visibilityAfterCompletion: .remainInChat,
            sourceResultID: sourceID)
        let encoded = try JSONEncoder().encode(item)
        let roundTrip = try JSONDecoder().decode(AgentTranscriptItem.self, from: encoded)
        #expect(roundTrip.id == uiID)
        #expect(roundTrip.sourceResultID == sourceID)
        var legacyJSON = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyJSON.removeValue(forKey: "sourceResultID")
        let legacy = try JSONDecoder().decode(AgentTranscriptItem.self,
            from: JSONSerialization.data(withJSONObject: legacyJSON))
        #expect(legacy.id == uiID)
        #expect(legacy.sourceResultID == nil)
    }

    @Test func transcriptDeduplicationPreservesFirstOriginalSourceAndUIIdentity() throws {
        let sourceID = UUID()
        var accumulator = AgentTranscriptAccumulator()
        let payload = HanlinEmbeddedResultPayload(ownerID: "fixture.embedded")
        let inserted = accumulator.insertUserVisibleResult(callID: "call", toolName: "fixture",
            rendererKind: .modernNative, request: .card, blocks: [],
            embeddedResultPayload: payload, sourceResultID: sourceID)
        #expect(inserted)
        let first = try #require(accumulator.items.first)
        #expect(first.sourceResultID == sourceID)
        #expect(first.id != sourceID)
        let insertedDuplicate = accumulator.insertUserVisibleResult(callID: "call", toolName: "fixture",
            rendererKind: .modernNative, request: .card, blocks: [],
            embeddedResultPayload: payload, sourceResultID: UUID())
        #expect(!insertedDuplicate)
        #expect(accumulator.items.count == 1)
        #expect(accumulator.items.first?.id == first.id)
        #expect(accumulator.items.first?.sourceResultID == sourceID)
    }

    @Test func onlyOriginalDispatcherInvocationSuppliesSourceResultIdentity() throws {
        let original = try invocation()
        #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: original.providerCallID,
            session: original.session, identity: call(original)) == nil)
        HanlinAISDKToolAdapter.$originalHostInvocation.withValue(original) {
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: original.providerCallID,
                session: original.session, identity: call(original)) == original.resultID)
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: original.providerCallID,
                session: original.session, identity: nil) == nil)
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: "unrelated-call",
                session: original.session, identity: call(original)) == nil)
        }
        #expect(HanlinAISDKToolAdapter.originalHostInvocation == nil)
    }

    @Test func inheritedParentTaskLocalCannotLabelChildOrDifferentInvocation() throws {
        let parent = try invocation()
        let child = try invocation(callID: parent.providerCallID)
        let differentInvocation = try invocation(session: parent.session, callID: parent.providerCallID,
            runID: parent.runID, step: parent.step)
        HanlinAISDKToolAdapter.$originalHostInvocation.withValue(parent) {
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: child.providerCallID,
                session: child.session, identity: call(child)) == nil)
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: parent.providerCallID,
                session: parent.session, identity: call(differentInvocation)) == nil)
            let differentRun = HanlinHostCallIdentity(session: parent.session, runID: UUID(), step: parent.step,
                providerCallID: parent.providerCallID, invocationID: parent.request.id,
                logicalToolID: parent.request.logicalToolID)
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: parent.providerCallID,
                session: parent.session, identity: differentRun) == nil)
        }
    }

    @Test func nativeContextCarriesOnlyTheMatchingOriginalInvocationThroughThePreparedExecutor() async throws {
        let parent = try invocation(), child = try invocation(callID: parent.providerCallID)
        let otherCall = try invocation(session: parent.session, callID: "another-call",
            runID: parent.runID, step: parent.step)
        let nextInvocation = try invocation(session: parent.session, callID: parent.providerCallID,
            runID: parent.runID, step: parent.step)
        let differentRun = HanlinHostCallIdentity(session: parent.session, runID: UUID(), step: parent.step,
            providerCallID: parent.providerCallID, invocationID: parent.request.id,
            logicalToolID: parent.request.logicalToolID)
        let cases: [(name: String, local: HanlinHostInvocation?, host: HanlinHostSession?,
                     identity: HanlinHostCallIdentity?, callID: String, alias: String, correlated: Bool, expectedCalls: Int)] = [
            ("matching", parent, parent.session, call(parent), parent.providerCallID, parent.request.aliasUsed, true, 1),
            ("no TaskLocal", nil, parent.session, call(parent), parent.providerCallID, parent.request.aliasUsed, false, 1),
            ("no Host session", parent, nil, call(parent), parent.providerCallID, parent.request.aliasUsed, false, 1),
            ("no call identity", parent, parent.session, nil, parent.providerCallID, parent.request.aliasUsed, false, 0),
            ("other provider call", parent, parent.session, call(otherCall), otherCall.providerCallID, parent.request.aliasUsed, false, 1),
            ("inherited parent in child", parent, child.session, call(child), child.providerCallID, parent.request.aliasUsed, false, 1),
            ("different invocation", parent, parent.session, call(nextInvocation), parent.providerCallID, parent.request.aliasUsed, false, 1),
            ("different run", parent, parent.session, differentRun, parent.providerCallID, parent.request.aliasUsed, false, 1),
            ("different alias", parent, parent.session, call(parent), parent.providerCallID, "other_embedded_fixture", false, 1)
        ]
        #expect(NativeToolExecutionContext(localeIdentifier: "en").originalHostInvocation == nil)
        for item in cases {
            let profile = ToolPresentationProfile.generic(toolName: item.alias)
            let schema = NativeToolSchema.function(name: item.alias, description: "Original context observation",
                parameters: NativeToolSchema.object(properties: [:], required: []))
            let source = HanlinCanonicalToolAuthority.NativeSource(
                entry: .init(name: item.alias, title: "Fixture", summary: "Fixture", presentationProfile: profile),
                canonicalSchema: schema, modelSchema: schema, preferredAlias: item.alias)
            let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [source], mcpTools: [])
            var calls = 0
            var received: [HanlinHostInvocation] = []
            let executors = AssistantToolBridge.Executors(executeNative: { _, _, _, nativeContext in
                calls += 1
                #expect(nativeContext.toolCallID == item.callID)
                if let original = nativeContext.originalHostInvocation { received.append(original) }
                return NativeToolResult(modelText: "Original native callback", outcome: .succeeded)
            }, executeScripting: { _, _ in NativeToolResult(modelText: "Unexpected", outcome: .failed) })
            let session = AssistantCapabilitySession(chatID: item.host?.conversationID.uuidString, isTemporaryChat: true)
            if let host = item.host { try session.bindHostSession(host) }
            session.hostCallIdentities[item.callID] = item.identity
            let adapter = HanlinAISDKToolAdapter(session: session,
                preparedTools: .init(authority: authority, executors: executors))
            let definition = try #require(adapter.allToolDefinitions().first { $0.name == item.alias })
            let output = try await HanlinAISDKToolAdapter.$originalHostInvocation.withValue(item.local) {
                try await definition.execute("{}", item.callID)
            }
            #expect(calls == item.expectedCalls && output.isError == (item.expectedCalls == 0),
                "Preserve the original pre-dispatch refusal for \(item.name)")
            #expect(received.count == (item.correlated ? 1 : 0), "Unexpected Host correlation for \(item.name)")
            if item.correlated {
                let forwarded = try #require(received.first)
                #expect(forwarded.resultID == parent.resultID && call(forwarded) == call(parent))
                #expect(forwarded.request.aliasUsed == parent.request.aliasUsed)
                #expect(forwarded.originalArgumentsJSON == parent.originalArgumentsJSON)
            }
            #expect(HanlinAISDKToolAdapter.originalHostInvocation == nil)
        }
    }

    @Test func nestedRealDispatcherOverridesParentAndRestoresItOnReturn() throws {
        let parent = try invocation(), child = try invocation()
        HanlinAISDKToolAdapter.$originalHostInvocation.withValue(parent) {
            HanlinAISDKToolAdapter.$originalHostInvocation.withValue(child) {
                #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: child.providerCallID,
                    session: child.session, identity: call(child)) == child.resultID)
                #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: parent.providerCallID,
                    session: parent.session, identity: call(parent)) == nil)
            }
            #expect(HanlinAISDKToolAdapter.originalSourceResultID(callID: parent.providerCallID,
                session: parent.session, identity: call(parent)) == parent.resultID)
        }
    }
}
