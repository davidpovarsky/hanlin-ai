import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing

@Suite("Original ScriptWidget exact JSON storage", .serialized)
struct HanlinScriptWidgetExactStorageTests {
    @Test func explicitNullRemainsStoredAcrossColdWidgetInvocations() throws {
        try exerciseColdStorage(payload: .null)
    }

    @Test func nestedArraysWithNullRetainOtherOriginalStorageKinds() throws {
        try exerciseColdStorage(payload: .array([
            .null, .integer(7), .bool(false),
            .object(["text": .string("שלום 🌍"), "missing": .null]),
            .array([.null, .number(1.25)])
        ]))
    }

    @Test func binaryDataKeepsItsOriginalInvalidJSONRejection() throws {
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: """
                async function $main() {
                  $render(ScriptWidget.createElement("text", {}, "Binary boundary"));
                }
                """, actions: [], families: ["systemMedium"])
        do {
            _ = try HanlinScriptWidgetRuntime.shared.run(program: program,
                values: ["binary": .data(Data([0xff, 0x00, 0x80]))], environment: [:])
            Issue.record("Non-JSON binary Data must retain its existing rejection")
        } catch {
            let cocoa = error as NSError
            #expect(cocoa.domain == NSCocoaErrorDomain)
            #expect(cocoa.code == 3840)
        }
    }

    private func exerciseColdStorage(payload: HanlinValue) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-widget-exact-storage-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
        let identity = HanlinScriptExtensions.HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.exact-storage"),
            packageID: try .init(validating: "package.exact-storage"), generation: 1,
            entrypointID: "widget.main", variantID: "variant.storage")
        let actions = [
            HanlinWidgetActionDeclaration(id: "write", kind: .function, handler: "writePayload"),
            HanlinWidgetActionDeclaration(id: "read", kind: .function, handler: "readPayload")
        ]
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: """
                async function $main() {
                  async function writePayload(event) {
                    if (!$storage.set("payload", event.parameters)) throw Error("write rejected");
                    $storage.set("writes", ($storage.get("writes") || 0) + 1);
                  }
                  async function readPayload() {
                    $storage.setString("reopenedJSON", JSON.stringify($storage.get("payload")));
                    $storage.set("reads", ($storage.get("reads") || 0) + 1);
                  }
                  if (__hanlinAction === "write") await writePayload(__hanlinEvent);
                  if (__hanlinAction === "read") await readPayload(__hanlinEvent);
                  $storage.setString("immediateJSON", JSON.stringify($storage.get("payload")));
                  $storage.set("hasPayloadKey", $storage.keys().includes("payload"));
                  $storage.set("flag", true);
                  $storage.set("fraction", 1.25);
                  $storage.setString("title", "ערך מקורי");
                  if (!$storage.setJSON("originalObject", {count: 3, nested: [null, false]})) {
                    throw Error("original JSON API rejected its object");
                  }
                  const object = $storage.getJSON("originalObject");
                  if (object.count !== 3 || object.nested[0] !== null || object.nested[1] !== false) {
                    throw Error("original JSON Data API changed");
                  }
                  $render(ScriptWidget.createElement("text", {}, "Exact JSON storage"));
                }
                """, actions: actions, families: ["systemMedium"])
        try program.validate(engine: .scriptwidget)
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        let widget = HanlinScriptExtensions.HanlinScriptWidgetSnapshot(identity: identity,
            displayName: "Exact storage", family: "systemMedium", validUntil: .distantFuture,
            engine: .scriptwidget, payload: .scriptwidget(.init(script: "",
                scriptRef: artifact.ref, scriptSHA256: artifact.sha256)), root: .init(kind: .text))
        let instance = HanlinWidgetInstance(identity: identity, engine: .scriptwidget, displayName: "Storage")
        try store.save(.init(schemaVersion: 2, generatedAt: .now, widgets: [widget],
            intentEntities: [], widgetInstances: [instance]))
        let context = HanlinWidgetActionContext(identity: identity, engine: .scriptwidget,
            artifactSHA256: artifact.sha256, family: "systemMedium", actions: actions)

        for (action, revision) in [("write", UInt64(1)), ("read", UInt64(2))] {
            let reopened = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
            let receipt = try HanlinWidgetActionExecutor.perform(.init(context: context,
                actionID: action, nonce: action + "-once", parameters: payload), store: reopened)
            #expect(receipt.applied)
            #expect(receipt.revision == revision)
            let state = try #require(try reopened.load()?.widgetStates.first { $0.identity == identity })
            #expect(state.values["payload"] == payload)
            #expect(state.values["hasPayloadKey"] == .bool(true))
            #expect(state.values["writes"] == .integer(1))
            #expect(state.values["flag"] == .bool(true))
            #expect(state.values["fraction"] == .number(1.25))
            #expect(state.values["title"] == .string("ערך מקורי"))
            #expect(state.values["originalObject"] == .object([
                "count": .integer(3), "nested": .array([.null, .bool(false)])
            ]))
            guard case let .string(immediate)? = state.values["immediateJSON"] else {
                Issue.record("The exact-value getter did not return the stored JSON value")
                return
            }
            #expect(try HanlinValue(jsonValue: HanlinJSONValue.decodeCanonicalJSON(
                Data(immediate.utf8), limits: .unbounded)) == payload)
            if action == "read" {
                #expect(state.values["reads"] == .integer(1))
                guard case let .string(cold)? = state.values["reopenedJSON"] else {
                    Issue.record("The cold invocation did not read the original persisted value")
                    return
                }
                #expect(try HanlinValue(jsonValue: HanlinJSONValue.decodeCanonicalJSON(
                    Data(cold.utf8), limits: .unbounded)) == payload)
            }
        }
    }
}
