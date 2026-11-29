import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import Testing

@Suite("Prepared mini app assistant tool projection")
struct HanlinPreparedAssistantToolProjectionTests {
    @Test("Both engines retain action schemas and the installed dedicated program",
          arguments: [HanlinRuntimeProfile.hanlinExpo, .hanlinNativeScript])
    func schemasAndActionCaseSurviveProjection(runtime: HanlinRuntimeProfile) throws {
        let snapshot = try package(runtime: runtime)
        let binding = try #require(snapshot.preparedAssistantTools().first)
        let action = try #require(binding.entrypoint.assistantTool?.actions.first)
        #expect(binding.actionID.rawValue == "LookupText")
        #expect(binding.tool.id.rawValue == "lookuptext")
        #expect(binding.tool.title == (try LocalizedValue(["en": action.title])))
        #expect(binding.tool.summary.values["en"] == "Find a saved text")
        #expect(binding.tool.inputSchema == action.inputSchema)
        #expect(binding.tool.outputSchema == action.outputSchema)
        #expect(binding.tool.inputSchema.root == .object([
            "$schema": .string(HanlinSchemaDialect.draft2020_12.rawValue),
            "type": .string("object"),
            "$defs": .object(["query": .object(["type": .string("string")])]),
            "properties": .object(["query": .object(["$ref": .string("#/$defs/query")])])
        ]))
        #expect(!binding.tool.requiresApproval)
        #expect(binding.exportedSymbol == action.id)
        #expect(binding.entrypoint.sourcePath != snapshot.entrypoints.first(where: { $0.kind == .app })?.sourcePath)
    }

    @Test("Installation, generation, bytes and exact entrypoint/action bind tool identity")
    func changedInstallationsCannotReuseToolIdentity() throws {
        let original = try #require(package().preparedAssistantTools().first)
        let generation = try #require(package(generation: 2).preparedAssistantTools().first)
        let installation = try #require(package(installation: "installed.other").preparedAssistantTools().first)
        let digest = try #require(package(sourceDigest: String(repeating: "c", count: 64)).preparedAssistantTools().first)
        let otherCase = try #require(package(action: "lookuptext").preparedAssistantTools().first)
        for changed in [generation, installation, digest, otherCase] {
            #expect(original != changed)
            #expect(original.providerInstanceID != changed.providerInstanceID)
        }
        #expect(original.tool.id == otherCase.tool.id) // Alias collision is resolved by canonical authority.
        #expect(try package(enabled: false).preparedAssistantTools().isEmpty)
        #expect(try package(runtime: .scriptingJSC).preparedAssistantTools().isEmpty)
    }

    @Test("An old filename-convention entry never becomes a prepared native tool")
    func legacyConventionIsNotPreparedAuthorization() throws {
        let original = try package()
        let entrypoints = original.entrypoints.map { entry in
            HanlinPackageEntrypointDescriptor(id: entry.id, kind: entry.kind, sourcePath: entry.sourcePath,
                exportedSymbol: entry.exportedSymbol, supportedContexts: entry.supportedContexts,
                runtimePolicyID: entry.kind == .assistantTool ? "assistant-tool-v1" : entry.runtimePolicyID,
                runtimeProfile: entry.runtimeProfile, compatibility: entry.compatibility,
                assistantTool: entry.assistantTool)
        }
        let legacy = HanlinStoredPackageSnapshot(record: original.record, entrypoints: entrypoints,
            enabled: true, availableGenerations: [1], manifest: original.manifest)
        #expect(try legacy.preparedAssistantTools().isEmpty)
    }

    @Test("Stored malformed declarations are rejected before catalog projection")
    func malformedStoredActionsAreNotProjected() throws {
        for count in [0, 2] {
            let snapshot = try package(actionCount: count)
            #expect(throws: HanlinPreparedAssistantToolError.invalidDeclaration) {
                try snapshot.preparedAssistantTools()
            }
        }
    }

    @Test("The exact registered handler and declared result renderer remain separate identities")
    func handlerAndEmbeddedResultIdentityArePreserved() throws {
        let snapshot = try package(exportedSymbol: "RegisteredLookup", embeddedResultID: "result.lookup")
        let binding = try #require(snapshot.preparedAssistantTools().first)
        #expect(binding.actionID.rawValue == "LookupText")
        #expect(binding.exportedSymbol == "RegisteredLookup")
        #expect(binding.tool.requiredCapabilities == [try HanlinCapabilityID(validating: "assistant-tool")])
        #expect(!binding.tool.requiredCapabilities.contains { $0.rawValue == "inter-app.share" })
        #expect(binding.embeddedResultID == "result.lookup")
        #expect(binding.entrypoint.sourcePath == "source/assistant/bundle.js")
        #expect(try snapshot.appDescriptor().actions.first?.handler != binding.entrypoint.sourcePath)
        let original = try #require(package().preparedAssistantTools().first)
        #expect(binding.providerInstanceID != original.providerInstanceID)
        #expect(throws: HanlinPreparedAssistantToolError.invalidDeclaration) {
            try package(embeddedResultID: "missing", includeEmbeddedResult: false).preparedAssistantTools()
        }
    }

    private func package(runtime: HanlinRuntimeProfile = .hanlinExpo, generation: UInt64 = 1,
                         installation: String = "installed.assistant", enabled: Bool = true,
                         sourceDigest: String = String(repeating: "a", count: 64),
                         action: String = "LookupText", actionCount: Int = 1,
                         exportedSymbol: String? = nil, embeddedResultID: String? = nil,
                         includeEmbeddedResult: Bool = true) throws -> HanlinStoredPackageSnapshot {
        let foreground = runtime == .hanlinNativeScript ? "source/nativescript/app/bundle.mjs" : "source/bundle.js"
        let path = runtime == .hanlinNativeScript ? "source/nativescript/assistant/bundle.mjs" : "source/assistant/bundle.js"
        let input: HanlinJSONValue = .object([
            "type": .string("object"),
            "$defs": .object(["query": .object(["type": .string("string")])]),
            "properties": .object(["query": .object(["$ref": .string("#/$defs/query")])])
        ])
        let inputSchema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            input.canonicalJSONData(), defaultDialect: .draft2020_12)
        let outputSchema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object"}"#.utf8), defaultDialect: .draft2020_12)
        let declaration = HanlinAssistantToolAction(id: action, title: "Look up text",
            summary: "Find a saved text", inputSchema: inputSchema, outputSchema: outputSchema,
            exportedSymbol: exportedSymbol, embeddedResultID: embeddedResultID)
        var entries: [HanlinPackageEntrypointDescriptor] = [
            .init(id: "app", kind: .app, sourcePath: foreground, supportedContexts: [.mainApplication],
                runtimePolicyID: "prepared-app-v1", runtimeProfile: runtime, compatibility: .supported),
            .init(id: "assistant.lookup", kind: .assistantTool, sourcePath: path,
                supportedContexts: [.mainApplication], runtimePolicyID: "prepared-assistant-tool-v1",
                runtimeProfile: runtime, compatibility: .supported,
                assistantTool: .init(title: "Assistant fixture", summary: "Dedicated package tools",
                    actions: Array(repeating: declaration, count: actionCount)))
        ]
        if let embeddedResultID, includeEmbeddedResult {
            entries.append(.init(id: embeddedResultID, kind: .embeddedResult, sourcePath: foreground,
                supportedContexts: [.mainApplication], runtimePolicyID: "embedded-result-v1",
                runtimeProfile: runtime, compatibility: .supported))
        }
        // This ordinary action deliberately remains in the foreground bundle.
        // It must not choose or supply the dedicated assistant program.
        let row: HanlinJSONValue = .object([
            "id": .string(action), "title": .string("Foreground action"),
            "handler": .string(String(foreground.dropFirst("source/".count))),
            "inputSchema": .object(["type": .string("object")])
        ])
        return .init(record: .init(installedPackageID: try .init(validating: installation),
            packageID: try .init(validating: "test.assistant"), version: try .init(validating: "1.0.0"),
            sourceDigest: sourceDigest, artifactDigest: String(repeating: "b", count: 64),
            activeGeneration: generation, installedAt: .distantPast, updatedAt: .distantPast),
            entrypoints: entries, enabled: enabled, availableGenerations: [generation],
            grantedCapabilities: [try .init(validating: "inter-app.share")],
            manifest: .init(name: "Assistant fixture", version: "1.0.0",
                unknownFields: ["hanlinRuntime": .string(runtime.rawValue), "actions": .array([row])]))
    }
}
