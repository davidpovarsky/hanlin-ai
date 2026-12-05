import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing

@Suite("Local ScriptWidget action parameter delivery", .serialized)
struct HanlinWidgetActionParametersTests {
    @Test func buttonParametersSurviveIntentSerializationAndLocalSourceExecution() throws {
        try exerciseLocalAction(isToggle: false)
    }

    @Test func toggleParametersRemainSeparateFromTheIntendedBooleanValue() throws {
        try exerciseLocalAction(isToggle: true)
    }

    private func exerciseLocalAction(isToggle: Bool) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-widget-action-parameters-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
        let identity = HanlinScriptExtensions.HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.action-parameters"),
            packageID: try .init(validating: "package.action-parameters"), generation: 1,
            entrypointID: "widget.main", variantID: "variant.parameters")
        let action = HanlinWidgetActionDeclaration(id: "capture",
            kind: isToggle ? .setValue : .function, handler: "capture",
            stateKey: isToggle ? "enabled" : nil)
        // Prepared source uses the original compiler's __hanlinEvent handoff;
        // the actual original native runtime executes and persists this handler.
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: """
                async function $main() {
                  async function capture(event) {
                    $storage.setString("parametersJSON", JSON.stringify(event.parameters));
                    $storage.setString("actionValueJSON", JSON.stringify(typeof event.value === "boolean" ? event.value : null));
                    $storage.set("callbackCount", ($storage.get("callbackCount") || 0) + 1);
                  }
                  if (__hanlinAction === "capture") { await capture(__hanlinEvent); }
                  $render(ScriptWidget.createElement("text", {}, "Action parameters"));
                }
                """,
            actions: [action], families: ["systemMedium"])
        try program.validate(engine: .scriptwidget)
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        let widget = HanlinScriptExtensions.HanlinScriptWidgetSnapshot(identity: identity, displayName: "Parameters",
            family: "systemMedium", validUntil: .distantFuture, engine: .scriptwidget,
            payload: .scriptwidget(.init(script: "", scriptRef: artifact.ref,
                scriptSHA256: artifact.sha256)), root: .init(kind: .text))
        let instance = HanlinWidgetInstance(identity: identity, engine: .scriptwidget, displayName: "Parameters")
        try store.save(.init(schemaVersion: 2, generatedAt: .now, widgets: [widget],
            intentEntities: [], widgetInstances: [instance]))
        let payload: HanlinValue = .object([
            "text": .string("שלום 👨‍👩‍👧"),
            "items": .array([.null, .bool(true), .integer(42), .number(1.25)]),
            "nested": .object(["empty": .array([]), "value": .bool(false)])
        ])
        let context = HanlinWidgetActionContext(identity: identity, engine: .scriptwidget,
            artifactSHA256: artifact.sha256, family: "systemMedium", actions: [action])
        let intent = try HanlinGenericWidgetActionIntent(command: .init(context: context,
            actionID: "capture", nonce: "parameter-tap",
            desiredValue: isToggle ? true : nil, parameters: payload))
        let restored = try JSONDecoder().decode(HanlinWidgetActionCommand.self,
            from: Data(intent.commandJSON.utf8))
        #expect(restored.parameters == payload)
        #expect(restored.desiredValue == (isToggle ? true : nil))

        let receipt = try HanlinWidgetActionExecutor.perform(restored, store: store)
        #expect(receipt.applied)
        #expect(receipt.revision == 1)
        let reopened = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
        let state = try #require(try reopened.load()?.widgetStates.first { $0.identity == identity })
        guard case let .string(parametersJSON)? = state.values["parametersJSON"] else {
            Issue.record("The source handler did not retain its action parameters")
            return
        }
        let delivered = try HanlinValue(jsonValue: HanlinJSONValue.decodeCanonicalJSON(
            Data(parametersJSON.utf8), limits: .unbounded))
        #expect(delivered == payload)
        #expect(state.values["actionValueJSON"] == .string(isToggle ? "true" : "null"))
        #expect(state.values["callbackCount"] == .integer(1))
        if isToggle { #expect(state.values["enabled"] == .bool(true)) }

        let repeated = try HanlinWidgetActionExecutor.perform(restored, store: reopened)
        #expect(!repeated.applied)
        #expect(repeated.revision == receipt.revision)
        #expect(try reopened.load()?.widgetStates.first { $0.identity == identity } == state)
    }
}
