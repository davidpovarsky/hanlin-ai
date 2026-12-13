import Foundation
import JavaScriptCore
import HanlinTranslationUI
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import HanlinWidgetCompiler
import HanlinScriptWidgetOriginal
import XCTest
#if canImport(UIKit)
import Darwin
import SwiftUI
import UIKit
#endif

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


#if canImport(UIKit)
    func testMountedActionRetiresOnUnmountAndFreshMountRemainsUsable() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HanlinNativePresentationLifetime-" + UUID().uuidString, isDirectory: true)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root.appendingPathComponent("Catalog", isDirectory: true))
        let local = root.appendingPathComponent("Session", isDirectory: true)
        let storage = HanlinNativePresentationStorage.extensionLocal(root: local)
        let identity = try makeIdentity()
        let declaration = HanlinNativePresentationMetadata(engine: .scriptwidget,
            sourcePath: "native/lifetime.jsx", sourceFormat: "jsx",
            actions: [.init(id: "choose", kind: .function, handler: "choose")])
        let source = """
            export function choose() {
              $storage.set("count", Number($storage.get("count") || 0) + 1);
            }
            export default function render() {
              $render(<vstack><text>{String($storage.get("count") || 0)}</text><button actionID="choose"><text>Choose value</text></button></vstack>);
            }
            """
        let program = try HanlinWidgetCompiler.preparePresentation(declaration,
            files: ["native/lifetime.jsx": Data(source.utf8)])
        _ = try publish(program, identity: identity, store: store)
        let first = HanlinNativePresentationRequest(identity: identity, kind: .snippet,
            actionName: "search", inputText: "first")
        let second = HanlinNativePresentationRequest(identity: identity, kind: .snippet,
            actionName: "search", inputText: "second")
        var firstEffects = 0
        var secondEffects = 0
        var firstDisappeared = false
        let firstView = HanlinNativePresentationContentView(request: first, store: store, storage: storage) { _ in
            firstEffects += 1
        }.onDisappear { firstDisappeared = true }

        try await withPresentationHost(AnyView(firstView)) { host in
            try await waitForPresentation {
                firstEffects == 1 && self.presentationElement(identifier: "hanlin.nativePresentation.action.choose",
                    requiringButton: true, in: host.view) != nil
            }
            // Hold the original private store's real lock. The action remains
            // pending across unmount without substituting an executor or clock.
            let lockPath = local.appendingPathComponent(".transaction.lock").path
            let descriptor = Darwin.open(lockPath, O_RDWR | O_NOFOLLOW)
            guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
            var locked = false
            defer {
                if locked { _ = Darwin.flock(descriptor, LOCK_UN) }
                _ = Darwin.close(descriptor)
            }
            guard Darwin.flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            locked = true
            try await activatePresentationAction("choose", in: host.view)
            try await waitForPresentation(timeout: .seconds(2)) {
                self.presentationElement(identifier: "hanlin.nativePresentation.loading", in: host.view) != nil
            }
            XCTAssertEqual(firstEffects, 1, "The action must still be pending behind the private storage lock.")
            host.rootView = AnyView(EmptyView())
            host.view.layoutIfNeeded()
            try await waitForPresentation(timeout: .seconds(2)) { firstDisappeared }
            guard Darwin.flock(descriptor, LOCK_UN) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            locked = false

            host.rootView = AnyView(HanlinNativePresentationContentView(
                request: second, store: store, storage: storage) { _ in secondEffects += 1 })
            host.view.layoutIfNeeded()
            try await waitForPresentation {
                secondEffects == 1 && self.presentationElement(identifier: "hanlin.nativePresentation.action.choose",
                    requiringButton: true, in: host.view) != nil
            }
            try await activatePresentationAction("choose", in: host.view)
            try await waitForPresentation { secondEffects == 2 }
            // The original engine and public control must still work after a
            // fresh mount. This settling window also observes late callbacks
            // from the retired view; it is not a process-closure claim.
            try await Task.sleep(for: .seconds(2))
            XCTAssertEqual(firstEffects, 1, "A retired view must not publish its pending action result.")
            XCTAssertEqual(secondEffects, 2, "The fresh mount must render and complete its own action.")
            XCTAssertNil(presentationElement(identifier: "hanlin.nativePresentation.error", in: host.view))
        }
    }

    // The mounted scene and accessibility traversal follow the existing
    // HanlinAgentHomeLiveMountTests helpers; no application/ModelContainer is created.
    private func withPresentationHost(_ content: AnyView,
                                      operation: @MainActor (UIHostingController<AnyView>) async throws -> Void) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "This regression requires the original UIKit test host's connected scene.")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(host)
    }

    private func activatePresentationAction(_ actionID: String, in view: UIView) async throws {
        let identifier = "hanlin.nativePresentation.action." + actionID
        try await waitForPresentation(timeout: .seconds(2)) {
            guard let element = self.presentationElement(identifier: identifier, requiringButton: true, in: view) else { return false }
            return !element.accessibilityTraits.contains(.notEnabled)
        }
        let element = try XCTUnwrap(presentationElement(identifier: identifier, requiringButton: true, in: view))
        _ = try XCTUnwrap(element.accessibilityActivate() ? true : nil, "The original native action must activate.")
    }

    private func waitForPresentation(timeout: Duration = .seconds(10),
                                     _ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !predicate(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        _ = try XCTUnwrap(predicate() ? true : nil, "The mounted presentation did not reach its expected state.")
    }

    private func presentationElement(identifier: String, requiringButton: Bool = false, in view: UIView) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            if (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier == identifier,
               !requiringButton || object.accessibilityTraits.contains(.button) {
                return object
            }
            if let view = object as? UIView {
                for child in view.subviews {
                    if let found = find(child) { return found }
                }
            }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject, let found = find(child) { return found }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject, let found = find(child) { return found }
                }
            }
            return nil
        }
        return find(view)
    }
#endif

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
