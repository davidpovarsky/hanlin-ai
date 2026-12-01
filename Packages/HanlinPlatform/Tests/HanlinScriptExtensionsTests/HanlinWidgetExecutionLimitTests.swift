import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
@testable import HanlinScriptExtensions
@testable import HanlinScriptWidgetOriginal
import HanlinWidgetCompiler
import JavaScriptCore
import Testing

@Suite("Original widget configurable execution boundaries", .serialized)
struct HanlinWidgetExecutionLimitTests {
    private func program(_ body: String) -> HanlinWidgetProgram {
        .init(engine: .scriptwidget, sourceSHA256: String(repeating: "a", count: 64),
              compilerSHA256: String(repeating: "b", count: 64),
              javaScript: "async function $main(){ \(body) }", actions: [], families: ["systemMedium"])
    }

    @Test func unboundedExecutionExceedsOldSourcePreparedNodesDepthPropertiesAndMaterialCaps() throws {
        #expect(HanlinOriginalScriptWidgetSession.maximumSourceBytes == nil)
        #expect(HanlinOriginalScriptWidgetSession.executionTimeout == nil)
        try HanlinOriginalScriptWidgetSession.validateSource(String(repeating: " ", count: 600_000))
        let source = "/*" + String(repeating: "x", count: 2_100_000) + "*/" + """
            const props = Object.fromEntries(Array.from({length:160}, (_,i)=>['p'+i,i]));
            const leaves = Array.from({length:1100}, ()=>ScriptWidget.createElement('text', props, 'שלום'));
            let tree = ScriptWidget.createElement('vstack', {}, leaves);
            for (let i=0;i<96;i++) tree = ScriptWidget.createElement('vstack', {backgroundMaterial:'thin'}, tree);
            $render(tree);
            """
        let result = try HanlinScriptWidgetRuntime.shared.run(program: program(source), values: [:], environment: [:])
        var stack = [(result.node, 1)]
        var count = 0, depth = 0, propertyCount = 0
        while let (node, level) = stack.popLast() {
            count += 1; depth = max(depth, level); propertyCount = max(propertyCount, node.props.count)
            for child in node.children {
                if case let .element(child) = child { stack.append((child, level + 1)) }
            }
        }
        #expect(count == 1_197 && depth == 98 && propertyCount == 160)
    }

    @Test func actualConfiguredOutputPropertiesAndMaterialsAreEnforced() throws {
        let rendered = program("$render(ScriptWidget.createElement('vstack',{backgroundMaterial:'thin'},ScriptWidget.createElement('text',{a:1,b:2,backgroundMaterial:'thin'},'שלום')));")
        let allowed = try HanlinScriptExecutionLimits(maximumOutputBytes: 20_000,
            maximumPropertiesPerElement: 3, maximumMaterialBackgrounds: 2)
        _ = try HanlinScriptWidgetRuntime.shared.run(program: rendered, values: [:], environment: [:], limits: allowed)
        for limits in [
            try HanlinScriptExecutionLimits(maximumOutputBytes: 1),
            try HanlinScriptExecutionLimits(maximumPropertiesPerElement: 2),
            try HanlinScriptExecutionLimits(maximumMaterialBackgrounds: 1)
        ] {
            #expect(throws: (any Error).self) {
                _ = try HanlinScriptWidgetRuntime.shared.run(program: rendered, values: [:], environment: [:], limits: limits)
            }
        }
        #expect(throws: (any Error).self) {
            _ = try HanlinScriptWidgetRuntime.shared.run(program: rendered, values: [:], environment: [:],
                limits: HanlinScriptExecutionLimits(maximumMemoryBytes: 1_024))
        }
    }

    @Test func compiledLoopDeadlineAndExplicitUnboundedCancellationUseOriginalSession() throws {
        let babel = try #require(HanlinOriginalScriptWidgetSession.supportScript("core.js"))
        let compiled = try ScriptWidgetCompiler.compile("while (true) { try { for (;;) {} } catch (_) {} }",
                                                        babelContent: babel).get()
        let context = try #require(JSContext())
        let session = ScriptWidgetExecutionSession(limits: try .init(timeoutMilliseconds: 40))
        ScriptWidgetExecutionGuard.install(on: context, session: session)
        context.evaluateScript(compiled)
        #expect(session.cancellation == .timeout)
        #expect(context.exception != nil)
        let unbounded = ScriptWidgetExecutionSession()
        #expect(unbounded.deadline == nil)
        let signal = DispatchSemaphore(value: 0)
        let cancellation = DispatchSemaphore(value: 0)
        let id = unbounded.registerCancellation { cancellation.signal() }
        #expect(id != nil)
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(20)) { unbounded.cancel(.explicit) }
        #expect(!unbounded.wait(for: signal))
        #expect(cancellation.wait(timeout: .now() + 1) == .success)
        #expect(unbounded.cancellation == .explicit)
    }

    @Test func compilerAndDynamicCacheCannotBypassConfiguredPreparedSourceBounds() throws {
        let source = "const value = 'a real cached compiler result'; value;"
        let babel = try #require(HanlinOriginalScriptWidgetSession.supportScript("core.js"))
        let output = try ScriptWidgetCompiler.compile(source, babelContent: babel).get()
        let key = ScriptWidgetTranspileCache.key(for: source, babelFingerprint: ScriptWidgetCompiler.fingerprint)
        ScriptWidgetTranspileCache.set(key, output)
        let context = try #require(JSContext())
        let session = ScriptWidgetExecutionSession(limits: try .init(maximumPreparedSourceBytes: 1))
        ScriptWidgetExecutionGuard.install(on: context, session: session)
        let encoded = String(decoding: try JSONEncoder().encode(source), as: UTF8.self)
        context.evaluateScript("__scriptWidgetPrepareEval(\(encoded))")
        #expect((context.exception?.toString() ?? "").contains("caller-selected"))
        let declaration = HanlinNativePresentationMetadata(engine: .scriptwidget, sourcePath: "view.jsx", sourceFormat: "jsx")
        #expect(throws: (any Error).self) {
            _ = try HanlinWidgetCompiler.preparePresentation(declaration, files: ["view.jsx": Data("export default function(){ $render(<text>text</text>); }".utf8)],
                limits: HanlinScriptExecutionLimits(maximumSourceBytes: 8))
        }
    }

    @Test func childAndPropertyCyclesRejectAndDeepPreparedCodableUsesNativeBoundary() throws {
        let array = NSMutableArray()
        array.add(array)
        defer { array.removeAllObjects() }
        #expect(throws: (any Error).self) { _ = try HanlinOriginalScriptWidgetSession.flattenedChildValues([array]) }
        #expect(throws: (any Error).self) { _ = try HanlinWidgetJSON.value(array) }
        var node = HanlinScriptWidgetPreparedNode(tag: "text", props: ["value": .string("שלום")], children: [])
        for _ in 0..<96 { node = .init(tag: "vstack", props: [:], children: [.element(node)]) }
        let encoded = try JSONEncoder().encode(node)
        #expect(try JSONDecoder().decode(HanlinScriptWidgetPreparedNode.self, from: encoded) == node)
        #expect(Set([node, node]).count == 1)
        var nested: Any = "leaf"
        for _ in 0..<80 { nested = [nested] }
        let scalar = try HanlinWidgetJSON.value(nested)
        _ = try HanlinWidgetJSON.object(scalar)
        // Apple Foundation decides its actual JSON nesting limit. We assert
        // clean parity with that result, never a fabricated product ceiling.
        for _ in 0..<1_024 { nested = [nested] }
        let native = Result { try JSONSerialization.data(withJSONObject: nested, options: [.fragmentsAllowed]) }
        let bridged = Result { try HanlinOriginalScriptWidgetSession.jsonData(nested) }
        switch (native, bridged) {
        case (.success, .success), (.failure, .failure): break
        default: Issue.record("Widget JSON must report Foundation's actual representation boundary.")
        }
    }

    @Test func moreThan32LiveSnapshotsKeepLeasesAndRespectExplicitCallerCount() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinSnapshotLimits-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var snapshots: [ScriptWidgetExecutionFiles] = []
        for _ in 0..<40 { snapshots.append(try .init(temporaryRoot: root)) }
        #expect(snapshots.count == 40)
        #expect(snapshots.allSatisfy { FileManager.default.fileExists(atPath: $0.directory.path) })
        #expect(throws: (any Error).self) { _ = try ScriptWidgetExecutionFiles(temporaryRoot: root, maximumActiveSnapshots: 40) }
        snapshots.removeLast()
        var extra: ScriptWidgetExecutionFiles? = try ScriptWidgetExecutionFiles(temporaryRoot: root, maximumActiveSnapshots: 40)
        let extraPath = try #require(extra?.directory.path)
        #expect(FileManager.default.fileExists(atPath: extraPath))
        extra = nil
        snapshots.removeAll()
    }

    @Test func actualSnapshotCopyExceedsOldEntryAndDepthLimitsAndEnforcesCallerBounds() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinSnapshotCopy-" + UUID().uuidString)
        let source = root.appendingPathComponent("Source")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<520 {
            try Data("data".utf8).write(to: source.appendingPathComponent("entry-\(index).txt"))
        }
        let deepPath = (0..<24).map { "level-\($0)" }.joined(separator: "/") + "/leaf.txt"
        #expect(ScriptWidgetPackageFiles.write(Data("deep".utf8), root: source, relative: deepPath))
        let receiptValue = try ScriptWidgetPackageFiles.directoryReceipt(root: root, relative: "Source")
        let receipt = try #require(receiptValue)
        func copy(_ limits: ScriptWidgetExecutionSnapshotLimits) throws -> URL {
            let destination = root.appendingPathComponent("Copy-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            try ScriptWidgetPackageFiles.copyExecutionPackage(root: root, relative: "Source", receipt: receipt,
                destination: destination, limits: limits)
            return destination
        }
        let destination = try copy(.init())
        #expect(ScriptWidgetPackageFiles.read(root: destination, relative: deepPath) == Data("deep".utf8))
        #expect(ScriptWidgetPackageFiles.read(root: destination, relative: "entry-519.txt") == Data("data".utf8))
        for limits in [
            ScriptWidgetExecutionSnapshotLimits(maximumEntries: 500),
            .init(maximumFileBytes: 3), .init(maximumTotalBytes: 3), .init(maximumDepth: 16)
        ] {
            #expect(throws: (any Error).self) { _ = try copy(limits) }
        }
        #expect(ScriptWidgetPackageFiles.removeTree(root: root, relative: destination.lastPathComponent))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }
}
