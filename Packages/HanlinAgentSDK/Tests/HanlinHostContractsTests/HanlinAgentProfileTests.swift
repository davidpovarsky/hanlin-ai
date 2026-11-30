import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing

@Suite struct HanlinAgentProfileTests {
    private func profile(_ name: String = "Document agent") -> HanlinAgentProfile {
        .init(name: name, model: .init(provider: "fixture", modelID: "model"))
    }
    private func selection(_ source: String, _ capability: String, _ exposure: HanlinAgentToolExposure,
                           kind: HanlinCapabilityKind = .tool, action: String? = nil) -> HanlinAgentToolSelection {
        .init(attachment: .init(reference: .init(kind: kind, sourceID: source, capabilityID: capability),
            title: capability, actionID: action), exposure: exposure)
    }
    private func tool(_ source: String, _ name: String) throws -> HanlinHostTool {
        let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: source),
                                         localToolID: try .init(validating: name))
        let revision = try HanlinDescriptorRevision(1)
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(Data(#"{"type":"object"}"#.utf8),
                                                                    defaultDialect: .draft2020_12)
        let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision, owner: .system,
            title: .init(["en": name]), summary: .init(["en": name]), inputSchema: schema, risk: .read, presentation: .init())
        return .init(route: .init(alias: name, logicalToolID: logical, descriptorRevision: revision),
                     descriptor: descriptor, writeGuarantee: .readOnly)
    }

    @Test func credentialsFreeRoundTripKeepsStableReferencesAndUnicode() throws {
        var original = profile("סוכן מסמכים")
        original.instructions = "קרא את המסמך ושמור מקורות."
        original.tools = [selection("native.system", "apple_notifications", .direct),
                          selection("native.system", "apple_system_information", .disabled)]
        original.presentationProfileID = "hanlin.research"
        original.presentationProfileVersion = 1
        original.children = [.init(agentID: UUID(), revision: 3, role: "Reviewer")]
        let restored = try HanlinAgentProfile.imported(from: original.exportedData())
        #expect(restored == original)
        #expect(restored.id == original.id && restored.revision == original.revision)
        let object = try #require(JSONSerialization.jsonObject(with: original.exportedData()) as? [String: Any])
        #expect(object["apiKey"] == nil && object["credentials"] == nil)
    }

    @Test func snapshotDoesNotChangeWhenEditedOrDuplicated() throws {
        let original = profile()
        var edited = original
        edited.instructions = "Changed"
        let clone = edited.duplicated(name: "Copy")
        #expect(original.instructions.isEmpty)
        #expect(clone.id != original.id && clone.revision == 1)
        #expect(edited.id == original.id)
    }

    @Test func defaultsDoNotImposeArtificialResourceCaps() {
        let value = profile()
        #expect(value.runtime.maxSteps == nil)
        #expect(value.runtime.maxConcurrentChildren == nil)
        #expect(value.runtime.timeoutSeconds == nil)
        #expect(value.appleOperationIDs == nil)
    }

    @Test func importRejectsUnknownSchemaAndInvalidIdentityConfiguration() throws {
        var value = profile()
        value.schemaVersion = 77
        #expect(throws: HanlinAgentProfileError.unsupportedSchema(77)) { try value.validate() }
        value.schemaVersion = 1
        value.children = [.init(agentID: value.id)]
        #expect(throws: (any Error).self) { try value.validate() }
        value.children = []
        value.runtime.maxConcurrentChildren = 0
        #expect(throws: (any Error).self) { try value.validate() }
    }

    @Test func importOfMinimalV1DefaultsMissingOptionalPreferences() throws {
        let id = UUID()
        let data = try JSONSerialization.data(withJSONObject: ["id": id.uuidString, "name": "Old agent",
            "model": ["provider": "fixture", "modelID": "model"]])
        let restored = try HanlinAgentProfile.imported(from: data)
        #expect(restored.id == id && restored.revision == 1)
        #expect(restored.tools.isEmpty && restored.defaultToolExposure == .deferred)
    }

    @Test func sameDisplayToolNameCannotCrossProviderScope() {
        var value = profile()
        value.tools = [selection("source-one", "read", .disabled), selection("source-two", "read", .direct)]
        #expect(value.exposure(for: .init(kind: .tool, sourceID: "source-one", capabilityID: "read")) == .disabled)
        #expect(value.exposure(for: .init(kind: .tool, sourceID: "source-two", capabilityID: "read")) == .direct)
        #expect(value.exposure(for: .init(kind: .tool, sourceID: "source-three", capabilityID: "read")) == .deferred)
    }

    @Test func explicitActionOverridesWildcardWithoutLosingOtherRules() {
        var value = profile()
        value.tools = [selection("server", "*", .disabled, kind: .mcp),
                       selection("server", "read", .direct, kind: .mcp)]
        #expect(value.exposure(for: .init(kind: .mcp, sourceID: "server", capabilityID: "read")) == .direct)
        #expect(value.exposure(for: .init(kind: .mcp, sourceID: "server", capabilityID: "write")) == .disabled)
    }

    @Test func resolvedScopeSeparatesDirectDeferredDisabled() throws {
        let ns = try HanlinConversationNamespace(app: "test", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: ns, sceneID: UUID(), generation: UUID())
        let direct = try tool("native.system", "direct")
        let deferred = try tool("native.system", "deferred")
        let disabled = try tool("native.system", "disabled")
        var value = profile()
        value.tools = [selection("native.system", "direct", .direct), selection("native.system", "disabled", .disabled)]
        let catalog = HanlinHostCatalog(revision: .init(1), context: context, tools: [direct, deferred, disabled])
        let scope = try HanlinAgentToolScope(profile: value, catalog: catalog)
        #expect(scope.directToolIDs == [direct.route.logicalToolID])
        #expect(scope.allowedToolIDs == [direct.route.logicalToolID, deferred.route.logicalToolID])
        value.tools.append(selection("native.system", "missing", .direct))
        #expect(throws: HanlinHostError.unknownTool) { try HanlinAgentToolScope(profile: value, catalog: catalog) }
    }

    @Test func originalConversationStoreRetainsPinnedProfileAndChildLineage() throws {
        let ns = try HanlinConversationNamespace(app: "test", account: "a", workspace: "w", space: "s")
        let run = UUID(), pinned = profile()
        let lineage = HanlinAgentRunLineage(parentSessionID: UUID(), parentRunID: UUID(), delegationID: UUID())
        let record = HanlinConversationRecord(namespace: ns, conversationID: UUID(), revision: 0,
            entries: [.init(runID: run, step: 0, sequence: 0, payload: .text("Actual output"))],
            agentProfileSnapshots: [run: pinned], agentRunLineage: [run: lineage])
        let restored = try JSONDecoder().decode(HanlinConversationRecord.self, from: JSONEncoder().encode(record))
        try restored.validate()
        #expect(restored.agentProfileSnapshots?[run] == pinned)
        #expect(restored.agentRunLineage?[run] == lineage)
        let legacy = HanlinConversationRecord(namespace: ns, conversationID: UUID(), revision: 0)
        let decoded = try JSONDecoder().decode(HanlinConversationRecord.self, from: JSONEncoder().encode(legacy))
        #expect(decoded.agentProfileSnapshots == nil && decoded.agentRunLineage == nil)
    }

    @Test func taskLocalSnapshotsAreIsolatedAcrossConcurrentChildren() async {
        let first = profile("One"), second = profile("Two")
        func read(_ value: HanlinAgentProfile) async -> UUID? {
            await HanlinAgentProfileContext.$current.withValue(value) {
                await Task.yield()
                return HanlinAgentProfileContext.current?.id
            }
        }
        async let a = read(first)
        async let b = read(second)
        #expect(await a == first.id)
        #expect(await b == second.id)
        #expect(HanlinAgentProfileContext.current == nil)
    }
}
