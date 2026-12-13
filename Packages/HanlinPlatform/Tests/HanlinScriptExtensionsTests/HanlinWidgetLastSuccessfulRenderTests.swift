import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptUI
@testable import HanlinScriptExtensions
import Testing

@Suite("Prepared widget last successful render", .serialized)
struct HanlinWidgetLastSuccessfulRenderTests {
    @Test(arguments: [HanlinPlatformContracts.HanlinWidgetEngine.expo, .scriptwidget])
    func failedRefreshRetainsVerifiedRenderAndDoesNotCommitStagedState(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        let fixture = try RenderFixture(engine: engine)
        defer { fixture.remove() }
        let first = fixture.prepare()
        let expected = try #require(first.cachedNode)
        let successful = try #require(try fixture.store.load())
        #expect(successful.widgetLastSuccessfulRenders.count == 1)
        try fixture.failNextRender()
        let before = try #require(try fixture.store.load())
        let fallback = fixture.prepare()
        #expect(fallback.cachedNode == expected)
        #expect(try fixture.store.load() == before, "Failed refresh must not commit staged script state or refresh its success timestamp")
        #expect(try fixture.store.load()?.widgetStates.first?.values["staged"] == nil)
        try fixture.store.publishWidgetTemplates([fixture.widget], intentEntities: [], translationApps: [],
            installedPackageIDs: [fixture.widget.identity.installedPackageID])
        #expect(try fixture.store.load()?.widgetLastSuccessfulRenders == successful.widgetLastSuccessfulRenders)
        #expect(fixture.prepare().cachedNode == expected, "Host republish must retain the last successful render")
    }

    enum Invalidation: CaseIterable, Sendable {
        case settings, inactive, removed, generation, program, family, expired
    }

    @Test(arguments: Invalidation.allCases)
    func fallbackNeverRestoresRevokedOrMismatchedContent(invalidation: Invalidation) throws {
        let fixture = try RenderFixture(engine: .scriptwidget)
        defer { fixture.remove() }
        _ = try #require(fixture.prepare().cachedNode)
        try fixture.failNextRender()
        try fixture.invalidate(invalidation)
        let output = fixture.prepare(family: invalidation == .family ? "systemLarge" : "systemMedium")
        guard case .failure = output else {
            Issue.record("Last successful render crossed a current authority or settings boundary: \(invalidation)")
            return
        }
    }

    @Test func corruptRenderBytesAreRejectedAndUninstallDropsCacheReferences() throws {
        let fixture = try RenderFixture(engine: .scriptwidget)
        defer { fixture.remove() }
        _ = try #require(fixture.prepare().cachedNode)
        let record = try #require(try fixture.store.load()?.widgetLastSuccessfulRenders.first)
        try Data("corrupt render".utf8).write(to: fixture.store.root.appending(path: record.renderRef))
        try fixture.failNextRender()
        guard case .failure = fixture.prepare() else {
            Issue.record("Corrupt cached render was accepted")
            return
        }
        try fixture.store.publishWidgetTemplates([], intentEntities: [], translationApps: [], installedPackageIDs: [])
        #expect(try fixture.store.load()?.widgetLastSuccessfulRenders.isEmpty == true)
    }

    @Test func precedingSnapshotWithoutRenderMetadataDecodesAndCopiesPreserveMetadata() throws {
        let fixture = try RenderFixture(engine: .expo)
        defer { fixture.remove() }
        _ = try #require(fixture.prepare().cachedNode)
        let snapshot = try #require(try fixture.store.load())
        let data = try JSONEncoder().encode(snapshot)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "widgetLastSuccessfulRenders")
        let preceding = try JSONDecoder().decode(HanlinScriptExtensionSnapshot.self,
            from: JSONSerialization.data(withJSONObject: object))
        #expect(preceding.widgetLastSuccessfulRenders.isEmpty)
        #expect(snapshot.replacing(states: []).widgetLastSuccessfulRenders == snapshot.widgetLastSuccessfulRenders)
        #expect(try JSONDecoder().decode(HanlinScriptExtensionSnapshot.self, from: data) == snapshot)
    }
}

private extension HanlinPreparedWidget {
    var cachedNode: HanlinCachedWidgetNode? {
        switch self {
        case let .expo(node, _): .expo(node)
        case let .scriptwidget(node, _): .scriptwidget(node)
        case .legacy, .failure: nil
        }
    }
}

private struct RenderFixture {
    let store: HanlinScriptExtensionStore
    let widget: HanlinScriptWidgetSnapshot
    let program: HanlinWidgetProgram
    var entityID: String {
        HanlinWidgetInstance(identity: widget.identity, engine: widget.engine, displayName: "Default").entityID
    }

    init(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "Hanlin-LKG-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = .init(root: root)
        let identity = HanlinScriptExtensionIdentity(installedPackageID: try .init(validating: "installed.lkg"),
            packageID: try .init(validating: "package.lkg"), generation: 1, entrypointID: "widget")
        let source = engine == .expo
            ? "function(props) { if (props.fail) throw new Error('refresh unavailable'); return {type:'TextView',props:{children:'Last success'}}; }"
            : "async function $main() { if ($storage.get('fail')) { $storage.set('staged',true); throw new Error('refresh unavailable'); } $render(ScriptWidget.createElement('text', {}, 'Last success')); }"
        program = .init(engine: engine, sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64), javaScript: source,
            actions: [], families: ["systemMedium"])
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        let payload: HanlinWidgetPayload = engine == .expo
            ? .expo(.init(layout: "", layoutRef: artifact.ref, layoutSHA256: artifact.sha256))
            : .scriptwidget(.init(script: "", scriptRef: artifact.ref, scriptSHA256: artifact.sha256))
        widget = .init(identity: identity, displayName: "Last good render", validUntil: .distantFuture,
            engine: engine, payload: payload, root: .init(kind: .text))
        try store.publishWidgetTemplates([widget], intentEntities: [], translationApps: [],
            installedPackageIDs: [identity.installedPackageID])
    }

    func remove() { try? FileManager.default.removeItem(at: store.root) }

    func prepare(family: String = "systemMedium") -> HanlinPreparedWidget {
        HanlinWidgetPreparation.prepare(store: store, entityID: entityID, family: family)
    }

    func failNextRender() throws {
        let (_, digest) = try store.loadProgram(for: widget)
        try store.update { snapshot in
            let snapshot = try #require(snapshot)
            return snapshot.replacing(states: [.init(identity: widget.identity, engine: widget.engine,
                artifactSHA256: digest, revision: 1, values: ["fail": .bool(true)])])
        }
    }

    func invalidate(_ kind: HanlinWidgetLastSuccessfulRenderTests.Invalidation) throws {
        try store.update { value in
            let snapshot = try #require(value)
            switch kind {
            case .settings:
                let current = try #require(snapshot.widgetInstances.first)
                return snapshot.replacing(instances: [.init(identity: current.identity, engine: current.engine,
                    displayName: current.displayName, settings: ["location": .string("changed")])])
            case .inactive:
                return snapshot.replacing(inactiveInstallations: [widget.identity.installedPackageID.rawValue])
            case .removed:
                return snapshot.replacing(widgets: [], instances: [])
            case .generation:
                let identity = HanlinScriptExtensionIdentity(installedPackageID: widget.identity.installedPackageID,
                    packageID: widget.identity.packageID, generation: 2, entrypointID: widget.identity.entrypointID)
                let replacement = HanlinScriptWidgetSnapshot(identity: identity, displayName: widget.displayName,
                    validUntil: .distantFuture, engine: widget.engine, payload: widget.payload, root: widget.root)
                return snapshot.replacing(widgets: [replacement],
                    instances: [.init(identity: identity, engine: widget.engine, displayName: "Default")])
            case .program:
                let changed = HanlinWidgetProgram(engine: program.engine, sourceSHA256: program.sourceSHA256,
                    compilerSHA256: program.compilerSHA256, javaScript: program.javaScript + "\n// new program",
                    actions: program.actions, families: program.families)
                let artifact = try store.storeArtifact(data: JSONEncoder().encode(changed),
                    installedPackageID: widget.identity.installedPackageID, generation: widget.identity.generation)
                let replacement = HanlinScriptWidgetSnapshot(identity: widget.identity, displayName: widget.displayName,
                    validUntil: .distantFuture, engine: widget.engine,
                    payload: .scriptwidget(.init(script: "", scriptRef: artifact.ref, scriptSHA256: artifact.sha256)), root: widget.root)
                return snapshot.replacing(widgets: [replacement], states: [.init(identity: widget.identity, engine: widget.engine,
                    artifactSHA256: artifact.sha256, revision: 1, values: ["fail": .bool(true)])])
            case .family: return snapshot
            case .expired:
                return snapshot.replacing(widgets: [.init(identity: widget.identity, displayName: widget.displayName,
                    validUntil: .distantPast, engine: widget.engine, payload: widget.payload, root: widget.root)])
            }
        }
    }
}

@Suite("Widget placement parameter input", .serialized)
struct HanlinWidgetPlacementParameterTests {
    @Test(arguments: [HanlinPlatformContracts.HanlinWidgetEngine.expo, .scriptwidget])
    func placementParameterReachesOriginalRenderAndSerializedAction(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        let fixture = try PlacementFixture(engine: engine)
        defer { fixture.remove() }
        let parameters: [String?] = [nil, "", "שלום", "\u{00e9}", "e\u{301}"]
        for (index, parameter) in parameters.enumerated() {
            let prepared = fixture.prepare(parameter)
            let result = try #require(prepared.placementResult)
            let expected = parameter ?? (engine == .scriptwidget ? "descriptor" : "<nil>")
            #expect(Data(result.text.utf8) == Data(("Parameter:" + expected).utf8))
            #expect(result.context.placementParameter.map({ Data($0.utf8) }) == parameter.map({ Data($0.utf8) }))

            let intent = try HanlinGenericWidgetActionIntent(command: .init(context: result.context,
                actionID: "capture", nonce: "placement-\(index)"))
            let restored = try JSONDecoder().decode(HanlinWidgetActionCommand.self,
                from: Data(intent.commandJSON.utf8))
            #expect(restored.context.placementParameter.map({ Data($0.utf8) }) == parameter.map({ Data($0.utf8) }))
            let receipt = try HanlinWidgetActionExecutor.perform(restored, store: fixture.store)
            #expect(receipt.applied)
            let saved = try fixture.store.load()
            let state = try #require(saved?.widgetStates.first)
            guard case let .string(captured)? = state.values["captured"] else {
                Issue.record("The original callback did not receive its placement input")
                return
            }
            #expect(Data(captured.utf8) == Data(expected.utf8))
            #expect(saved?.widgetInstances.first?.settings == ["shared": .string("unchanged")])
        }
    }

    @Test(arguments: [HanlinPlatformContracts.HanlinWidgetEngine.expo, .scriptwidget])
    func fallbackRequiresExactOptionalParameterAndKeepsOriginalSingleSlot(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        let cases: [(String?, String?)] = [(nil, ""), ("", nil), ("\u{00e9}", "e\u{301}"), ("first", "second")]
        for (cachedParameter, otherParameter) in cases {
            let fixture = try PlacementFixture(engine: engine)
            defer { fixture.remove() }
            let successful = try #require(fixture.prepare(cachedParameter).placementResult)
            try fixture.failNextRender()
            let matching = try #require(fixture.prepare(cachedParameter).placementResult)
            #expect(Data(matching.text.utf8) == Data(successful.text.utf8))
            guard case .failure = fixture.prepare(otherParameter) else {
                Issue.record("A cached render crossed an optional or exact UTF-8 parameter boundary")
                return
            }
        }

        let fixture = try PlacementFixture(engine: engine)
        defer { fixture.remove() }
        _ = try #require(fixture.prepare("first").placementResult)
        let latest = try #require(fixture.prepare("second").placementResult)
        let stored = try fixture.store.load()
        let snapshot = try #require(stored)
        #expect(snapshot.widgetLastSuccessfulRenders.count == 1)
        #expect(snapshot.widgetLastSuccessfulRenders.first?.placementParameter == "second")
        try fixture.failNextRender()
        guard case .failure = fixture.prepare("first") else {
            Issue.record("The prior parameter reused the replacement cache slot")
            return
        }
        let retained = try #require(fixture.prepare("second").placementResult)
        #expect(Data(retained.text.utf8) == Data(latest.text.utf8))
    }

    @Test func precedingContextAndRenderWireOmitTheOptionalPlacementField() throws {
        let identity = HanlinScriptExtensionIdentity(installedPackageID: try .init(validating: "installed.placement"),
            packageID: try .init(validating: "package.placement"), generation: 1, entrypointID: "widget")
        let digest = String(repeating: "a", count: 64)
        let context = HanlinWidgetActionContext(identity: identity, engine: .expo,
            artifactSHA256: digest, family: "systemMedium", presentationRevision: 7)
        let record = HanlinWidgetLastSuccessfulRender(identity: identity, engine: .expo,
            family: "systemMedium", programSHA256: digest, settings: [:],
            renderRef: "Artifacts/render.json", renderSHA256: digest, renderedAt: .init(timeIntervalSince1970: 0))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let contextData = try encoder.encode(context)
        let recordData = try encoder.encode(record)
        let rawContext = try JSONSerialization.jsonObject(with: contextData)
        let rawRecord = try JSONSerialization.jsonObject(with: recordData)
        let contextObject = try #require(rawContext as? [String: Any])
        let recordObject = try #require(rawRecord as? [String: Any])
        #expect(contextObject["placementParameter"] == nil)
        #expect(recordObject["placementParameter"] == nil)
        let decodedContext = try JSONDecoder().decode(HanlinWidgetActionContext.self, from: contextData)
        let decodedRecord = try JSONDecoder().decode(HanlinWidgetLastSuccessfulRender.self, from: recordData)
        #expect(decodedContext.placementParameter == nil)
        #expect(decodedContext.presentationRevision == 7)
        #expect(decodedRecord.placementParameter == nil)
        let reencodedContext = try encoder.encode(decodedContext)
        let reencodedRecord = try encoder.encode(decodedRecord)
        #expect(reencodedContext == contextData)
        #expect(reencodedRecord == recordData)
    }

    @Test func legacySnapshotRefusesAnExplicitParameterWithoutChangingDefaultBehavior() throws {
        let fixture = try PlacementFixture(engine: .expo)
        defer { fixture.remove() }
        let legacy = HanlinScriptWidgetSnapshot(identity: fixture.widget.identity, displayName: "Legacy",
            family: "systemMedium", validUntil: .distantFuture, engine: .legacy,
            payload: .legacy(.init(kind: .text)), root: .init(kind: .text))
        try fixture.store.save(.init(schemaVersion: 2, generatedAt: .now, widgets: [legacy], intentEntities: []))
        let entityID = HanlinWidgetInstance(identity: legacy.identity, engine: .legacy, displayName: "Legacy").entityID
        let original = HanlinWidgetPreparation.prepare(store: fixture.store, entityID: entityID, family: "systemMedium")
        guard case .legacy = original else {
            Issue.record("The original unconfigured legacy path changed")
            return
        }
        let explicit = HanlinWidgetPreparation.prepare(store: fixture.store, entityID: entityID,
            family: "systemMedium", placementParameter: "")
        guard case .failure = explicit else {
            Issue.record("Legacy rendering silently ignored an explicit placement parameter")
            return
        }
    }
}

private extension HanlinPreparedWidget {
    var placementResult: (text: String, context: HanlinWidgetActionContext)? {
        switch self {
        case let .expo(node, context):
            guard case let .object(root) = node, case let .object(props)? = root["props"],
                  case let .string(text)? = props["children"] else { return nil }
            return (text, context)
        case let .scriptwidget(node, context):
            guard case let .value(.string(text))? = node.children.first else { return nil }
            return (text, context)
        case .legacy, .failure: return nil
        }
    }
}

private struct PlacementFixture {
    let store: HanlinScriptExtensionStore
    let widget: HanlinScriptWidgetSnapshot
    let digest: String

    init(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "Hanlin-Placement-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = .init(root: root)
        let identity = HanlinScriptExtensionIdentity(installedPackageID: try .init(validating: "installed.placement"),
            packageID: try .init(validating: "package.placement"), generation: 1, entrypointID: "widget")
        let source = engine == .expo ? """
            function(props, environment) {
              if (props.fail) throw new Error("refresh unavailable");
              const parameter = Object.prototype.hasOwnProperty.call(environment, "widget-param")
                ? environment["widget-param"] : "<nil>";
              return {type: "Button", props: {target: "capture", children: "Parameter:" + parameter,
                onButtonPress: function() { return {captured: parameter}; }}};
            }
            """ : """
            async function $main() {
              if ($storage.get("fail")) throw new Error("refresh unavailable");
              const parameter = Object.prototype.hasOwnProperty.call($widget, "widget-param")
                ? $getenv("widget-param") : "<nil>";
              if (__hanlinAction === "capture") { $storage.setString("captured", parameter); }
              $render(ScriptWidget.createElement("text", {}, "Parameter:" + parameter));
            }
            """
        let action = HanlinWidgetActionDeclaration(id: "capture", kind: engine == .expo ? .expoCallback : .function,
            handler: engine == .scriptwidget ? "capture" : nil)
        let program = HanlinWidgetProgram(engine: engine, sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64), javaScript: source,
            actions: [action], families: ["systemMedium"])
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        digest = artifact.sha256
        let payload: HanlinWidgetPayload = engine == .expo
            ? .expo(.init(layout: "", layoutRef: artifact.ref, layoutSHA256: artifact.sha256))
            : .scriptwidget(.init(script: "", environment: ["widget-param": .string("descriptor")],
                scriptRef: artifact.ref, scriptSHA256: artifact.sha256))
        widget = .init(identity: identity, displayName: "Placement parameter", family: "systemMedium",
            validUntil: .distantFuture, engine: engine, payload: payload, root: .init(kind: .text))
        let instance = HanlinWidgetInstance(identity: identity, engine: engine, displayName: "Default",
            settings: ["shared": .string("unchanged")])
        try store.save(.init(schemaVersion: 2, generatedAt: .now, widgets: [widget],
            intentEntities: [], widgetInstances: [instance]))
    }

    func remove() { try? FileManager.default.removeItem(at: store.root) }

    func prepare(_ parameter: String?) -> HanlinPreparedWidget {
        let entityID = HanlinWidgetInstance(identity: widget.identity, engine: widget.engine, displayName: "Default").entityID
        return HanlinWidgetPreparation.prepare(store: store, entityID: entityID, family: "systemMedium",
            placementParameter: parameter)
    }

    func failNextRender() throws {
        try store.update { current in
            let snapshot = try #require(current)
            return snapshot.replacing(states: [.init(identity: widget.identity, engine: widget.engine,
                artifactSHA256: digest, revision: 1, values: ["fail": .bool(true)])])
        }
    }
}

extension HanlinWidgetLastSuccessfulRenderTests {
    @Test(arguments: [HanlinPlatformContracts.HanlinWidgetEngine.expo, .scriptwidget])
    func fallbackRejectsDifferentSettingsEncoding(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        let composed = HanlinValue.string("\u{00e9}")
        let decomposed = HanlinValue.string("e\u{301}")
        let cases: [([String: HanlinValue], [String: HanlinValue])] = [
            (["label": composed], ["label": decomposed]),
            (["content": .array([.object(["label": composed])])],
             ["content": .array([.object(["label": decomposed])])])
        ]
        for (original, changed) in cases {
            #expect(original == changed)
            let originalData = try HanlinScriptExtensionStore.encoded(original)
            let changedData = try HanlinScriptExtensionStore.encoded(changed)
            #expect(originalData != changedData)

            let fixture = try RenderFixture(engine: engine)
            defer { fixture.remove() }
            try fixture.replaceSettings(original)
            _ = try #require(fixture.prepare().cachedNode)
            try fixture.failNextRender()
            try fixture.replaceSettings(changed)
            let loaded = try fixture.store.load()
            let before = try #require(loaded)
            let current = try #require(before.widgetInstances.first)
            let persistedSettings = try HanlinScriptExtensionStore.encoded(current.settings)
            #expect(persistedSettings == changedData)
            let beforeData = try HanlinScriptExtensionStore.encoded(before)

            guard case .failure = fixture.prepare() else {
                Issue.record("A cached render crossed a settings encoding boundary")
                return
            }
            let after = try fixture.store.load()
            let afterData = try HanlinScriptExtensionStore.encoded(after)
            #expect(afterData == beforeData)
        }
    }

    @Test(arguments: [HanlinPlatformContracts.HanlinWidgetEngine.expo, .scriptwidget])
    func fallbackRetainsIdenticallyEncodedSettings(engine: HanlinPlatformContracts.HanlinWidgetEngine) throws {
        var original: [String: HanlinValue] = [:]
        original["z"] = .string("last")
        original["a"] = .array([.object(["label": .string("\u{00e9}")])])
        var reordered: [String: HanlinValue] = [:]
        reordered["a"] = original["a"]
        reordered["z"] = original["z"]
        let originalData = try HanlinScriptExtensionStore.encoded(original)
        let reorderedData = try HanlinScriptExtensionStore.encoded(reordered)
        #expect(originalData == reorderedData)

        let fixture = try RenderFixture(engine: engine)
        defer { fixture.remove() }
        try fixture.replaceSettings(original)
        let expected = try #require(fixture.prepare().cachedNode)
        try fixture.failNextRender()
        try fixture.replaceSettings(reordered)
        let loaded = try fixture.store.load()
        let before = try #require(loaded)
        let beforeData = try HanlinScriptExtensionStore.encoded(before)
        let fallback = try #require(fixture.prepare().cachedNode)
        #expect(fallback == expected)
        let after = try fixture.store.load()
        let afterData = try HanlinScriptExtensionStore.encoded(after)
        #expect(afterData == beforeData)
    }
}

private extension RenderFixture {
    func replaceSettings(_ settings: [String: HanlinValue]) throws {
        let loaded = try store.load()
        let snapshot = try #require(loaded)
        let current = try #require(snapshot.widgetInstances.first)
        // Save the exact replacement even when Swift value equality is unchanged.
        try store.save(snapshot.replacing(instances: [
            .init(identity: current.identity, engine: current.engine,
                displayName: current.displayName, settings: settings)
        ]))
    }
}
