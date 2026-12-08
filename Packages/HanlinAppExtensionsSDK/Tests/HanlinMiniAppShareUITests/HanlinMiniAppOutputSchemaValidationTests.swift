import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing
@testable import HanlinMiniAppShareUI

struct HanlinMiniAppOutputSchemaValidationTests {
    @Test func theOriginalEngineValidatesTheExactSelectedOutput() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8),
            defaultDialect: .draft2020_12)
        try HanlinMiniAppOutputSchemaValidation.validate(schema, .object(["text": .string("שלום🙂")]))
        #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema, .object(["text": .integer(1)]))
        }
        #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema,
                .object(["text": .string("valid"), "private": .string("not permitted")]))
        }
    }

    @Test func unsupportedSchemasCannotBeConfirmedByIgnoringTheirAssertions() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"$schema":"https://unavailable.example/dialect","$vocabulary":{"https://unavailable.example/vocab":true}}"#.utf8))
        #expect(throws: HanlinNativePresentationError.outputSchemaUnavailable) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema, .string("plausible"))
        }
    }

    @Test("Native schema validation preserves exact Int64 while Rich retains Binary64",
          arguments: [Int64.min, Int64.max, 9_007_199_254_740_993])
    func nativeIntegerAssertionsUseExactJSON(value: Int64) throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data("{\"const\":\(value)}".utf8), defaultDialect: .draft2020_12)
        try HanlinMiniAppOutputSchemaValidation.validateNative(schema, .integer(value))
        let adjacent = value == Int64.max ? value - 1 : value + 1
        #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
            try HanlinMiniAppOutputSchemaValidation.validateNative(schema, .integer(adjacent))
        }
        #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
            try HanlinMiniAppOutputSchemaValidation.validate(schema, .integer(value))
        }
    }

    @Test func nativeSchemaAdapterRetainsOfflineFailureMapping() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"$schema":"https://unavailable.example/dialect","$vocabulary":{"https://unavailable.example/vocab":true}}"#.utf8))
        #expect(throws: HanlinNativePresentationError.outputSchemaUnavailable) {
            try HanlinMiniAppOutputSchemaValidation.validateNative(schema, .string("plausible"))
        }
        let finite = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"number"}"#.utf8), defaultDialect: .draft2020_12)
        let nonFinite: [HanlinValue] = [.number(.infinity), .number(-.infinity), .number(.nan)]
        for output in nonFinite {
            #expect(throws: HanlinNativePresentationError.outputSchemaRejected) {
                try HanlinMiniAppOutputSchemaValidation.validateNative(finite, output)
            }
        }
    }

    @Test("The typed durable output confirms through the real native schema adapter",
          arguments: [HanlinNativePresentationKind.snippet, .share])
    func persistedInt64ConfirmsWithoutANumberConversion(kind: HanlinNativePresentationKind) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-native-schema-boundary-" + UUID().uuidString)
            .resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.native.schema"),
            packageID: try .init(validating: "package.native.schema"),
            generation: 1, entrypointID: "present")
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data("{\"const\":\(Int64.max)}".utf8), defaultDialect: .draft2020_12)
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: "async function $main() { $presentation.setResult(0); $render(ScriptWidget.createElement('text', {}, 'Typed storage fixture')); }",
            actions: [], families: ["systemLarge"])
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        try store.save(.init(schemaVersion: 2, generatedAt: .now,
            intentEntities: [.init(identity: identity, id: "present", displayName: "Typed output",
                nativePresentation: .init(engine: .scriptwidget, programRef: artifact.ref,
                    programSHA256: artifact.sha256, outputSchema: schema))]))
        let request = HanlinNativePresentationRequest(identity: identity, kind: kind,
            actionName: "present", requiresConfirmation: true)
        let prepared = try HanlinNativePresentationExecutor.prepare(request, store: store)
        #expect(prepared.hasOutput)
        let files = try #require(FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: nil)?.allObjects as? [URL])
        let url = try #require(files.first { $0.lastPathComponent == request.sessionID.uuidString + ".json" })
        var state = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        // Seed only the typed output using the original persistence codec. This
        // tests the durable/confirmation boundary; JavaScript produced 0 above,
        // not Int64.max. It is not evidence of a JavaScript or Apple UI producer.
        state["output"] = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(HanlinValue.integer(Int64.max)))
        try JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]).write(to: url, options: .atomic)
        let result = try HanlinNativePresentationExecutor.confirm(request,
            revision: prepared.revision, store: .init(root: root),
            validateOutput: HanlinMiniAppOutputSchemaValidation.validateNative)
        #expect(result == .integer(Int64.max))
        #expect(try HanlinNativePresentationExecutor.confirm(request,
            revision: prepared.revision, store: .init(root: root)) == result)
    }
}
