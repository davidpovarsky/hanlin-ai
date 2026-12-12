import Foundation
import JavaScriptCore
import HanlinTranslationUI
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import HanlinWidgetCompiler
import HanlinScriptWidgetOriginal
import XCTest

@MainActor
final class HanlinNativePresentationTests: XCTestCase {
    func testNativeSnippetHasIndependentDurableSessionsWithoutWidgetInstances() throws {
        try withStore { store in
            let identity = try makeIdentity()
            let declaration = HanlinNativePresentationMetadata(engine: .scriptwidget,
                sourcePath: "native/panel.tsx", sourceFormat: "tsx",
                actions: [.init(id: "choose", kind: .function, handler: "choose"),
                    .init(id: "enabled", kind: .setValue, stateKey: "enabled")])
            let source = """
                export function choose(event: {parameters: {id: string}}) {
                  $storage.set("selected", event.parameters.id);
                  $storage.set("count", Number($storage.get("count") || 0) + 1);
                }
                export default function render() {
                  const input = $getenv("presentation");
                  $render(<vstack><text>{input.inputText}</text><text>{$storage.get("selected") || "none"}</text><toggle actionID="enabled" stateKey="enabled" on={Boolean($storage.get("enabled"))}><text>Enabled</text></toggle><text>{String($storage.get("count") || 0)}</text></vstack>);
                }
                """
            let program = try HanlinWidgetCompiler.preparePresentation(declaration,
                files: ["native/panel.tsx": Data(source.utf8)])
            let descriptor = try publish(program, identity: identity, store: store)
            let first = HanlinNativePresentationRequest(identity: identity, kind: .snippet,
                actionName: "search", inputText: "בראשית")
            let second = HanlinNativePresentationRequest(identity: identity, kind: .snippet,
                actionName: "search", inputText: "שבת")
            let initial = try HanlinNativePresentationExecutor.prepare(first, store: store)
            guard case let .scriptwidget(_, context) = initial.prepared else { return XCTFail("Expected original ScriptWidget renderer") }
            let command = HanlinWidgetActionCommand(context: context, actionID: "choose", nonce: "tap-1",
                parameters: .object(["id": .string("Genesis 1:1")]))
            _ = try HanlinNativePresentationExecutor.prepare(first, store: store, action: command)
            _ = try HanlinNativePresentationExecutor.prepare(first, store: store, action: command)
            let toggle = HanlinWidgetActionCommand(context: context, actionID: "enabled", nonce: "toggle-on", desiredValue: true)
            let nativeToggle = try HanlinNativePresentationToggleIntent(command: toggle, value: true)
            XCTAssertTrue(nativeToggle.value)
            let toggled = try HanlinNativePresentationExecutor.prepare(first, store: store, action: toggle)
            guard case let .scriptwidget(toggledNode, _) = toggled.prepared else { return XCTFail("Expected native toggle state") }
            let toggleNode = toggledNode.children.compactMap { child -> HanlinScriptWidgetPreparedNode? in
                if case let .element(node) = child, node.tag == "toggle" { return node }
                return nil
            }.first
            XCTAssertEqual(toggleNode?.props["on"], .bool(true))
            let reopened = HanlinScriptExtensionStore(root: store.root)
            let result = try HanlinNativePresentationExecutor.prepare(first, store: reopened)
            XCTAssertTrue(text(in: result.prepared).contains("Genesis 1:1"))
            XCTAssertEqual(text(in: result.prepared).last, "1")
            let untouched = try HanlinNativePresentationExecutor.prepare(second, store: reopened)
            XCTAssertTrue(text(in: untouched.prepared).contains("none"))
            XCTAssertEqual(try reopened.load()?.widgetInstances.count, 0)
            XCTAssertEqual(try reopened.load()?.widgets.count, 0)
            XCTAssertEqual(try reopened.load()?.intentEntities.first?.nativePresentation, descriptor)
        }
    }

    func testTranslationUsesOriginalAsyncAPIAndReturnsNativeFinishEffect() throws {
        let metadata = HanlinNativePresentationMetadata(engine: .scriptwidget,
            sourcePath: "native/panel.jsx", sourceFormat: "jsx")
        let source = """
            export default async function render() {
              const documents = await $documents.list();
              const text = $getenv("presentation").inputText;
              $presentation.expandSheet();
              $presentation.finish(text + " — תוצאה");
              $render(<text>{String(documents.length)}</text>);
            }
            """
        let program = try HanlinWidgetCompiler.preparePresentation(metadata, files: ["native/panel.jsx": Data(source.utf8)])
        let result = try HanlinScriptWidgetRuntime.shared.run(program: program, values: [:], environment: [
            "presentation": .object(["kind": .string("translationUI"), "inputText": .string("מקור"), "allowsReplacement": .bool(true)])
        ])
        XCTAssertTrue(result.presentationEffect.expandsSheet)
        XCTAssertTrue(result.presentationEffect.finishRequested)
        XCTAssertEqual(result.presentationEffect.replacementText, "מקור — תוצאה")
    }

    func testOriginalDynamicIslandCapturesAllSevenNativeRegionsAndFunctionComponents() throws {
        let metadata = HanlinNativePresentationMetadata(engine: .scriptwidget,
            sourcePath: "native/island.tsx", sourceFormat: "tsx")
        let source = """
            function Region(props: {name: string}) { return <text>{props.name}</text>; }
            export default function render() {
              $component("Region", Region);
              $dynamic_island({
                expanded: {leading: <Region name="leading"/>, trailing: <Region name="trailing"/>,
                  center: <Region name="center"/>, bottom: <Region name="bottom"/>},
                compactLeading: <Region name="compact-leading"/>,
                compactTrailing: <Region name="compact-trailing"/>, minimal: <Region name="minimal"/>
              });
            }
            """
        let program = try HanlinWidgetCompiler.preparePresentation(metadata, files: ["native/island.tsx": Data(source.utf8)])
        let result = try HanlinScriptWidgetRuntime.shared.run(program: program, values: [:], environment: [:])
        let island = try XCTUnwrap(result.dynamicIsland)
        let nodes = [island.expandedLeading, island.expandedTrailing, island.expandedCenter,
            island.expandedBottom, island.compactLeading, island.compactTrailing, island.minimal]
        XCTAssertEqual(nodes.compactMap { $0 }.count, 7)
        XCTAssertEqual(nodes.compactMap { $0 }.map(\.tag), Array(repeating: "text", count: 7))
        XCTAssertEqual(result.node.tag, "vstack")

        // Scalar text is not an original element node. This one-element output
        // also exceeds the removed host material and frozen-JSON quotas.
        let largeSource = """
            export default function render() {
              $render(<text>{Array(1100).fill("x".repeat(1024))}</text>);
            }
            """
        let large = try HanlinWidgetCompiler.preparePresentation(metadata,
            files: ["native/island.tsx": Data(largeSource.utf8)])
        let largeResult = try HanlinScriptWidgetRuntime.shared.run(program: large, values: [:], environment: [:])
        XCTAssertEqual(largeResult.node.children.count, 1100)
        XCTAssertGreaterThan(try JSONEncoder().encode(largeResult.node).count, 1_048_576)

        let nestedSource = """
            export default function render() {
              let children: unknown = ["leaf"];
              for (let i = 0; i < 80; i++) children = [children];
              $render(<text>{children}</text>);
            }
            """
        let nested = try HanlinWidgetCompiler.preparePresentation(metadata,
            files: ["native/island.tsx": Data(nestedSource.utf8)])
        let nestedResult = try HanlinScriptWidgetRuntime.shared.run(program: nested, values: [:], environment: [:])
        XCTAssertEqual(nestedResult.node.children, [.value(.string("leaf"))])

        let configured = try HanlinScriptExecutionLimits(maximumSourceBytes: 4_096, maximumElementNodes: 8)
        let excessiveElements = """
            export default function render() {
              $render(<vstack>{Array.from({length: \(configured.maximumElementNodes!)}, () => <text>x</text>)}</vstack>);
            }
            """
        let invalid = try HanlinWidgetCompiler.preparePresentation(metadata,
            files: ["native/island.tsx": Data(excessiveElements.utf8)])
        XCTAssertThrowsError(try HanlinScriptWidgetRuntime.shared.run(program: invalid, values: [:], environment: [:], limits: configured))
        XCTAssertThrowsError(try HanlinWidgetCompiler.preparePresentation(metadata,
            files: ["native/island.tsx": Data(String(repeating: " ",
                count: configured.maximumSourceBytes! + 1).utf8)], limits: configured))
    }

    func testNativePresentationRejectsRemovedGenerationAndDifferentProductStore() throws {
        try withStore { store in
            let identity = try makeIdentity()
            let declaration = HanlinNativePresentationMetadata(engine: .scriptwidget, sourcePath: "native/panel.jsx", sourceFormat: "jsx")
            let program = try HanlinWidgetCompiler.preparePresentation(declaration,
                files: ["native/panel.jsx": Data("export default function render(){ $render(<text>current</text>); }".utf8)])
            _ = try publish(program, identity: identity, store: store)
            let request = HanlinNativePresentationRequest(identity: identity, kind: .snippet, actionName: "search")
            _ = try HanlinNativePresentationExecutor.prepare(request, store: store)
            let other = HanlinScriptExtensionStore(root: store.root.appendingPathComponent("OtherProduct"))
            XCTAssertThrowsError(try HanlinNativePresentationExecutor.prepare(request, store: other))
            try store.save(.init(schemaVersion: 2, generatedAt: .now))
            XCTAssertThrowsError(try HanlinNativePresentationExecutor.prepare(request, store: store))
        }
    }

    func testExpoLayoutEntryUsesItsDeclaredFormatRegardlessOfFileExtension() throws {
        let declaration = HanlinNativePresentationMetadata(engine: .expo,
            sourcePath: "native/layout.json", sourceFormat: "expo-layout")
        let source = #"props => ({ type: "TextView", props: { text: props.label } })"#
        let program = try HanlinWidgetCompiler.preparePresentation(declaration,
            files: ["native/layout.json": Data(source.utf8), "bundle.js": Data("unrelated invalid source".utf8)])
        let context = try XCTUnwrap(JSContext())
        let check: @convention(block) () -> Void = {}
        context.setObject(check, forKeyedSubscript: "__scriptWidgetCheckExecution" as NSString)
        let layout = try XCTUnwrap(context.evaluateScript(program.javaScript))
        XCTAssertNil(context.exception)
        let rendered = try XCTUnwrap(layout.call(withArguments: [["label": "מקור מקורי"]])?.toDictionary())
        XCTAssertNil(context.exception)
        let properties = try XCTUnwrap(rendered["props"] as? [String: Any])
        XCTAssertEqual(properties["text"] as? String, "מקור מקורי")
        XCTAssertThrowsError(try HanlinWidgetCompiler.preparePresentation(declaration,
            files: ["native/layout.json": Data([0xff])]))

        // This valid Expo program crosses the former shared source/compiled/
        // JSON-output limits. Expo keeps its own original runtime semantics.
        let text = String(repeating: "e", count: 2_097_153)
        let largeSource = "props => ({type: 'TextView', props: {text: '" + text + "'}})"
        let large = try HanlinWidgetCompiler.preparePresentation(declaration,
            files: ["native/layout.json": Data(largeSource.utf8)])
        let originalOutput = try HanlinExpoWidgetsRuntime.shared.render(layout: large.javaScript).get()
        XCTAssertEqual((originalOutput["props"] as? [String: Any])?["text"] as? String, text)
        try withStore { store in
            let identity = try makeIdentity()
            _ = try publish(large, identity: identity, store: store)
            let rendered = try HanlinNativePresentationExecutor.prepare(
                .init(identity: identity, kind: .snippet, actionName: "search"), store: store)
            guard case let .expo(node, _) = rendered.prepared,
                  case let .object(fields) = node,
                  case let .object(props)? = fields["props"] else {
                return XCTFail("Expected original Expo prepared dictionary")
            }
            XCTAssertEqual(props["text"], .string(text))
        }
    }

    func testExpoReloadButtonUsesOriginalConfirmedSnippetActionAndKeepsToggleFence() throws {
        try withStore { store in
            let identity = try makeIdentity()
            let declaration = HanlinNativePresentationMetadata(engine: .expo,
                sourcePath: "native/reload.json", sourceFormat: "expo-layout",
                actions: [.init(id: "refresh", kind: .reload), .init(id: "choose", kind: .expoCallback)])
            let source = """
                (props, environment) => React.createElement(VStack, {},
                  React.createElement(Button, {
                    target: "refresh",
                    onPress: () => { throw new Error("Reload must not call onPress"); }
                  }, React.createElement(Text, {}, "Refresh")),
                  React.createElement(Button, {
                    target: "choose",
                    onPress: () => {
                      const count = (props.count || 0) + 1;
                      return { ...props, count, __hanlinPresentationEffect: { output: { count } } };
                    }
                  }, React.createElement(Text, {}, "Choose")),
                  React.createElement(Toggle, {
                    target: "refresh", isOn: false,
                    onIsOnChange: () => { throw new Error("Reload is not a Boolean action"); }
                  }, React.createElement(Text, {}, "Unsupported reload toggle")),
                  React.createElement(Button, { target: "undeclared" },
                    React.createElement(Text, {}, "Undeclared"))
                )
                """
            let program = try HanlinWidgetCompiler.preparePresentation(declaration,
                files: ["native/reload.json": Data(source.utf8)])
            XCTAssertEqual(program.actions, declaration.actions)
            _ = try publish(program, identity: identity, store: store)
            let request = HanlinNativePresentationRequest(identity: identity, kind: .snippet,
                actionName: "search", requiresConfirmation: true)

            @MainActor
            func commands(_ execution: HanlinNativePresentationExecution) -> [HanlinWidgetActionCommand] {
                var captured: [HanlinWidgetActionCommand] = []
                let view = HanlinNativePresentationView(prepared: execution.prepared) { command, role, label in
                    XCTAssertNil(role)
                    captured.append(command)
                    return label
                }
                // The original Expo renderer calls its builders while preparing
                // the tree. This exercises the presentation adapter, not a system tap.
                _ = view.body
                XCTAssertEqual(captured.map(\.actionID), ["refresh", "choose"])
                return captured
            }

            let initial = try HanlinNativePresentationExecutor.prepare(request, store: store)
            guard case let .expo(_, context) = initial.prepared else {
                return XCTFail("Expected the original Expo native presentation")
            }
            let initialCommands = commands(initial)
            let reload = try XCTUnwrap(initialCommands.first { $0.actionID == "refresh" })
            XCTAssertEqual(reload.context, context)
            XCTAssertEqual(reload.target, "refresh")
            XCTAssertFalse(reload.nonce.isEmpty)
            XCTAssertNil(reload.desiredValue)
            XCTAssertNil(reload.parameters)
            let intent = try HanlinNativePresentationActionIntent(command: reload)
            let transported = try JSONDecoder().decode(HanlinWidgetActionCommand.self,
                from: Data(intent.commandJSON.utf8))
            XCTAssertEqual(transported, reload)

            let refreshed = try HanlinNativePresentationExecutor.prepare(request, store: store, action: transported)
            XCTAssertEqual(refreshed.revision, initial.revision + 1)
            XCTAssertFalse(refreshed.hasOutput)
            XCTAssertEqual(try HanlinNativePresentationExecutor.prepare(request, store: store,
                action: transported).revision, refreshed.revision)
            let staleChoice = try XCTUnwrap(initialCommands.first { $0.actionID == "choose" })
            XCTAssertThrowsError(try HanlinNativePresentationExecutor.prepare(request, store: store,
                action: staleChoice)) { error in
                guard case HanlinNativePresentationError.staleAction = error else {
                    return XCTFail("Expected the original stale-revision fence, got \(error)")
                }
            }

            let choice = try XCTUnwrap(commands(refreshed).first { $0.actionID == "choose" })
            let chosen = try HanlinNativePresentationExecutor.prepare(request, store: store, action: choice)
            XCTAssertEqual(chosen.revision, refreshed.revision + 1)
            XCTAssertTrue(chosen.hasOutput)
            let currentReload = try XCTUnwrap(commands(chosen).first { $0.actionID == "refresh" })
            let current = try HanlinNativePresentationExecutor.prepare(request, store: store, action: currentReload)
            XCTAssertEqual(current.revision, chosen.revision + 1)
            XCTAssertTrue(current.hasOutput)
            XCTAssertEqual(try HanlinNativePresentationExecutor.confirm(request, revision: current.revision,
                store: store), .object(["count": .integer(1)]))
            XCTAssertThrowsError(try HanlinNativePresentationExecutor.prepare(request, store: store,
                action: currentReload)) { error in
                guard case HanlinNativePresentationError.sessionEnded = error else {
                    return XCTFail("Expected the original completed-session fence, got \(error)")
                }
            }

            let cancelled = HanlinNativePresentationRequest(identity: identity, kind: .snippet,
                actionName: "search", requiresConfirmation: true)
            let cancellable = try HanlinNativePresentationExecutor.prepare(cancelled, store: store)
            let cancelledReload = try XCTUnwrap(commands(cancellable).first { $0.actionID == "refresh" })
            try HanlinNativePresentationExecutor.cancel(cancelled, store: store)
            XCTAssertThrowsError(try HanlinNativePresentationExecutor.prepare(cancelled, store: store,
                action: cancelledReload)) { error in
                guard case HanlinNativePresentationError.sessionEnded = error else {
                    return XCTFail("Expected the original cancellation fence, got \(error)")
                }
            }
        }
    }

    private func publish(_ program: HanlinWidgetProgram, identity: HanlinScriptExtensionIdentity,
                         store: HanlinScriptExtensionStore) throws -> HanlinNativePresentationDescriptor {
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        let descriptor = HanlinNativePresentationDescriptor(engine: program.engine, programRef: artifact.ref,
            programSHA256: artifact.sha256)
        try store.save(.init(schemaVersion: 2, generatedAt: .now,
            intentEntities: [.init(identity: identity, id: "search", displayName: "Search", nativePresentation: descriptor)]))
        return descriptor
    }

    private func makeIdentity() throws -> HanlinScriptExtensionIdentity {
        .init(installedPackageID: try .init(validating: "installed.native-presentation"),
            packageID: try .init(validating: "package.native-presentation"),
            generation: 1, entrypointID: "appIntents")
    }

    private func withStore(_ body: (HanlinScriptExtensionStore) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(.init(root: root))
    }

    private func text(in prepared: HanlinPreparedWidget) -> [String] {
        guard case let .scriptwidget(node, _) = prepared else { return [] }
        func collect(_ node: HanlinScriptWidgetPreparedNode) -> [String] {
            node.children.flatMap { child -> [String] in
                switch child {
                case let .element(element): return collect(element)
                case let .value(.string(value)): return [value]
                default: return []
                }
            }
        }
        return collect(node)
    }
}
