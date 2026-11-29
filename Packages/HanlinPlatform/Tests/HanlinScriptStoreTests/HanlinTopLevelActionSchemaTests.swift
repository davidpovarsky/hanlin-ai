import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import Testing

@Suite("Stored top-level action schemas")
struct HanlinTopLevelActionSchemaTests {
    @Test("Declared input and output schemas survive descriptor projection and round-trip",
          arguments: [HanlinRuntimeProfile.hanlinExpo, .hanlinNativeScript])
    func declaredSchemasSurviveDescriptorRoundTrip(runtime: HanlinRuntimeProfile) throws {
        let input: HanlinJSONValue = .object([
            "$schema": .string(HanlinSchemaDialect.draft2020_12.rawValue),
            "type": .string("object"),
            "$defs": .object(["query": .object(["type": .string("string"), "minLength": .integer(1)])]),
            "properties": .object(["query": .object(["$ref": .string("#/$defs/query")])]),
            "required": .array([.string("query")])
        ])
        let output: HanlinJSONValue = .object([
            "$schema": .string(HanlinSchemaDialect.draft2020_12.rawValue),
            "type": .string("object"),
            "properties": .object([
                "matches": .object(["type": .string("array"), "items": .object(["type": .string("string")])])
            ]),
            "required": .array([.string("matches")]),
            "additionalProperties": .bool(false)
        ])
        let snapshot = try package(runtime: runtime, schemas: ["inputSchema": input, "outputSchema": output])
        let descriptor = try snapshot.appDescriptor()
        let action = try #require(descriptor.actions.first)
        #expect(descriptor.actions.count == 1)
        #expect(action.id.rawValue == "LookupText")
        #expect(action.handler == snapshot.entrypoints[0].sourcePath)
        #expect(action.inputSchema.root == input)
        #expect(action.outputSchema?.root == output)

        let restored = try HanlinAppDescriptor.decodeAndValidate(descriptor.canonicalJSONData())
        let restoredAction = try #require(restored.actions.first)
        #expect(restoredAction.inputSchema.root == input)
        #expect(restoredAction.outputSchema?.root == output)
        #expect(restored.entryPoints == descriptor.entryPoints)
    }

    @Test("Actions without declared schemas retain the existing defaults")
    func absentSchemasKeepExistingDefaults() throws {
        let descriptor = try package(schemas: [:]).appDescriptor()
        let action = try #require(descriptor.actions.first)
        #expect(action.inputSchema.dialect == .draft2020_12)
        #expect(action.inputSchema.root == .object([
            "$schema": .string(HanlinSchemaDialect.draft2020_12.rawValue)
        ]))
        #expect(action.outputSchema == nil)
        #expect(action.handler == "source/bundle.js")
    }

    @Test("Malformed declared input or output schemas are rejected instead of discarded")
    func malformedDeclaredSchemasAreRejected() throws {
        let invalidDeclarations: [[String: HanlinJSONValue]] = [
            ["inputSchema": .string("not a schema")],
            ["outputSchema": .array([])],
            ["inputSchema": .object(["$schema": .integer(1)])],
            ["outputSchema": .object(["$schema": .string("relative-dialect")])]
        ]
        for schemas in invalidDeclarations {
            let snapshot = try package(schemas: schemas)
            #expect(throws: HanlinContractError.self) {
                try snapshot.appDescriptor()
            }
        }
    }

    private func package(
        runtime: HanlinRuntimeProfile = .hanlinExpo,
        schemas: [String: HanlinJSONValue]
    ) throws -> HanlinStoredPackageSnapshot {
        let path = runtime == .hanlinNativeScript
            ? "source/nativescript/app/bundle.mjs"
            : "source/bundle.js"
        var action: [String: HanlinJSONValue] = [
            "id": .string("LookupText"),
            "title": .string("Look up text"),
            "handler": .string(String(path.dropFirst("source/".count))),
            "capability": .string("inter-app.share")
        ]
        action.merge(schemas) { _, declared in declared }
        let manifest = HanlinScriptingManifest(
            name: "Action schemas", version: "1.0.0",
            unknownFields: [
                "hanlinRuntime": .string(runtime.rawValue),
                "actions": .array([.object(try HanlinObject(uniqueMembers: action.map { (key: $0.key, value: $0.value) }))])
            ]
        )
        let record = HanlinInstalledPackageRecord(
            schemaVersion: 1,
            installedPackageID: try .init(validating: "installed.schemas"),
            packageID: try .init(validating: "package.schemas"),
            version: try .init(validating: "1.0.0"),
            sourceDigest: String(repeating: "a", count: 64),
            artifactDigest: String(repeating: "b", count: 64),
            activeGeneration: 1, installedAt: .distantPast, updatedAt: .distantPast
        )
        return HanlinStoredPackageSnapshot(
            record: record,
            entrypoints: [
                .init(id: "app", kind: .app, sourcePath: path,
                      supportedContexts: [.mainApplication], runtimePolicyID: "foreground-app-v1",
                      runtimeProfile: runtime, compatibility: .supported),
                .init(id: "LookupText", kind: .appIntent, sourcePath: path, exportedSymbol: "LookupText",
                      supportedContexts: [.appIntent, .mainApplication],
                      runtimePolicyID: "prepared-foreground-action-v1",
                      runtimeProfile: runtime, compatibility: .supported)
            ],
            enabled: true, availableGenerations: [1],
            grantedCapabilities: [try .init(validating: "inter-app.share")], manifest: manifest
        )
    }
}
