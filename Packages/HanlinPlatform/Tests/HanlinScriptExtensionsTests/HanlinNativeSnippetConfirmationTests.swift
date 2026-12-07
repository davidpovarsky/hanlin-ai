import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing

@Suite("Confirmed native MiniApp snippet lifecycle", .serialized)
struct HanlinNativeSnippetConfirmationTests {
    @Test("Expo callback output survives reopen and is the exact confirmed result")
    func expoOutputRoundTrip() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        let action = try command(initial, nonce: "choose")
        let updated = try fixture.prepare(action: action)
        let reopened = try HanlinNativePresentationExecutor.prepare(fixture.request,
            store: .init(root: fixture.root))
        #expect(reopened.revision == updated.revision)
        let output = try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: reopened.revision, store: .init(root: fixture.root))
        #expect(output == .object(["count": .integer(1), "label": .string("שלום")]))
        #expect(String(decoding: try HanlinShortcutValueCodec.encodeJSON(output), as: UTF8.self)
            == #"{"count":1,"label":"שלום"}"#)
        // Confirmation is idempotent, but later callbacks cannot mutate its result.
        #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: reopened.revision, store: fixture.store) == output)
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare(action: action) }
        try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
        #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: reopened.revision, store: fixture.store) == output)
    }

    @Test("Re-renders retain a revision; old controls and old confirmations are rejected")
    func displayedRevisionFencesCallbacks() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        #expect(try fixture.prepare().revision == initial.revision)
        let first = try command(initial, nonce: "one")
        let next = try fixture.prepare(action: first)
        #expect(next.revision == initial.revision + 1)
        // An acknowledged retry cannot repeat the callback or advance its revision.
        #expect(try fixture.prepare(action: first).revision == next.revision)
        let stale = try command(initial, nonce: "different-old-event")
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare(action: stale) }
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.confirm(fixture.request,
                revision: initial.revision, store: fixture.store)
        }
        let current = try fixture.prepare()
        #expect(current.revision == next.revision)
        #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: current.revision, store: fixture.store)
            == .object(["count": .integer(1), "label": .string("שלום")]))
    }

    @Test("Cancellation before the first render seals that exact session")
    func cancellationTombstone() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
        try HanlinNativePresentationExecutor.cancel(fixture.request, store: .init(root: fixture.root))
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare() }
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.confirm(fixture.request, revision: 1, store: fixture.store)
        }
        let sibling = fixture.sibling()
        let initial = try HanlinNativePresentationExecutor.prepare(sibling, store: fixture.store)
        let updated = try HanlinNativePresentationExecutor.prepare(sibling, store: fixture.store,
            action: command(initial, nonce: "sibling"))
        #expect(try HanlinNativePresentationExecutor.confirm(sibling, revision: updated.revision,
            store: fixture.store) == .object(["count": .integer(1), "label": .string("שלום")]))
    }

    @Test("Cancellation after output prevents both confirmation and stale callbacks")
    func cancellationAfterInteraction() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        let updated = try fixture.prepare(action: command(initial, nonce: "first"))
        let pending = try command(updated, nonce: "pending")
        try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare(action: pending) }
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.confirm(fixture.request,
                revision: updated.revision, store: fixture.store)
        }
    }

    @Test("Internal state is not an implicit output; explicit JSON null remains a result")
    func explicitOutputOnly() throws {
        let missing = try Fixture(output: nil)
        defer { missing.remove() }
        let first = try missing.prepare()
        let updated = try missing.prepare(action: command(first, nonce: "internal-only"))
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.confirm(missing.request,
                revision: updated.revision, store: missing.store)
        }
        let null = try Fixture(output: "null")
        defer { null.remove() }
        let start = try null.prepare()
        let result = try null.prepare(action: command(start, nonce: "null"))
        #expect(try HanlinNativePresentationExecutor.confirm(null.request,
            revision: result.revision, store: null.store) == .null)
    }

    @Test("A reused UUID with changed input cannot reset or downgrade a confirmed session")
    func immutableSessionRequest() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        let updated = try fixture.prepare(action: command(initial, nonce: "first"))
        for confirmation in [true, false] {
            let altered = HanlinNativePresentationRequest(identity: fixture.request.identity, kind: .snippet,
                sessionID: fixture.request.sessionID, actionName: "present", inputText: "different",
                requiresConfirmation: confirmation ? true : nil)
            #expect(throws: HanlinNativePresentationError.self) {
                _ = try HanlinNativePresentationExecutor.prepare(altered, store: fixture.store)
            }
        }
        #expect(try fixture.prepare().revision == updated.revision)
    }

    @Test("Old requests, effects and action contexts decode without requiring new fields")
    func backwardsCompatibleEncoding() throws {
        let fixture = try Fixture(confirmed: false)
        defer { fixture.remove() }
        let data = try JSONEncoder().encode(fixture.request)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["requiresConfirmation"] == nil)
        #expect(try JSONDecoder().decode(HanlinNativePresentationRequest.self, from: data).requiresConfirmation == nil)
        let execution = try fixture.prepare()
        guard case let .expo(_, context) = execution.prepared else { throw HanlinNativePresentationError.invalidState }
        let contextData = try JSONEncoder().encode(context)
        let contextObject = try #require(JSONSerialization.jsonObject(with: contextData) as? [String: Any])
        #expect(contextObject["presentationRevision"] == nil)
        #expect(try JSONDecoder().decode(HanlinWidgetActionContext.self, from: contextData).presentationRevision == nil)
        let effect = try JSONDecoder().decode(HanlinNativePresentationEffect.self, from: Data("{}".utf8))
        #expect(effect.output == nil)
        #expect(effect.keyboardEdits.isEmpty)
        let explicitNull = try JSONDecoder().decode(HanlinNativePresentationEffect.self,
            from: Data(#"{"output":null}"#.utf8))
        #expect(explicitNull.output == .null)
        #expect(try JSONDecoder().decode(HanlinNativePresentationEffect.self,
            from: JSONEncoder().encode(explicitNull)).output == .null)
        // The original unconfirmed Show path retains its repeat/render behavior.
        let action = try command(execution, nonce: "legacy")
        _ = try fixture.prepare(action: action)
        _ = try fixture.prepare(action: action)
    }

    @Test("A persisted session written before output and terminal fields still reopens")
    func oldPersistedSessionMigration() throws {
        let fixture = try Fixture(confirmed: false)
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        _ = try fixture.prepare(action: command(initial, nonce: "legacy"))
        let files = try #require(FileManager.default.enumerator(at: fixture.root,
            includingPropertiesForKeys: nil)?.allObjects as? [URL])
        let stateURL = try #require(files.first { $0.lastPathComponent == fixture.request.sessionID.uuidString + ".json" })
        var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: stateURL)) as? [String: Any])
        object.removeValue(forKey: "output")
        object.removeValue(forKey: "terminal")
        object.removeValue(forKey: "requiresConfirmation")
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]).write(to: stateURL)
        let reopened = try fixture.prepare()
        #expect(reopened.revision > initial.revision)
    }

    @Test("Confirmed sessions reject a command without the displayed revision")
    func missingRevisionCannotInvokeConfirmedAction() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        guard case let .expo(_, context) = initial.prepared else { throw HanlinNativePresentationError.invalidState }
        let old = HanlinWidgetActionContext(identity: context.identity, engine: context.engine,
            artifactSHA256: context.artifactSHA256, family: context.family, environment: context.environment,
            actions: context.actions, resources: context.resources, presentation: context.presentation)
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try fixture.prepare(action: .init(context: old, actionID: "choose", nonce: "old"))
        }
        #expect(try fixture.prepare().revision == initial.revision)
    }

    @Test("The original ScriptWidget runtime commits JSON output through its installed API")
    func scriptWidgetOutput() throws {
        let fixture = try Fixture(script: #"$presentation.setResult({label: 'שלום', selected: [true, null, 3]});"#)
        defer { fixture.remove() }
        let result = try fixture.prepare()
        #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: result.revision, store: fixture.store)
            == .object(["label": .string("שלום"), "selected": .array([.bool(true), .null, .integer(3)])]))
    }

    @Test("ScriptWidget rejects non-JSON results instead of silently dropping values",
          arguments: ["undefined", "{value: undefined}", "NaN", "{value: Infinity}", "() => 1"])
    func scriptWidgetRejectsNonJSON(expression: String) throws {
        let fixture = try Fixture(script: "$presentation.setResult(" + expression + ");")
        defer { fixture.remove() }
        #expect(throws: (any Error).self) { _ = try fixture.prepare() }
    }

    @Test("Share uses the same installed action, durable output and cancellation", arguments: [false, true])
    func shareUsesOriginalSession(scriptWidget: Bool) throws {
        let fixture = try Fixture(script: scriptWidget ? "$presentation.setResult({selected: true});" : nil, kind: .share)
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        #expect(initial.hasOutput == scriptWidget)
        let result = scriptWidget ? initial : try fixture.prepare(action: command(initial, nonce: "share-select"))
        #expect(result.hasOutput)
        let reopened = try fixture.prepare()
        #expect(reopened.hasOutput)
        #expect(reopened.revision == result.revision)
        let output = try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: reopened.revision, store: fixture.store)
        #expect(output == (scriptWidget
            ? .object(["selected": .bool(true)])
            : .object(["count": .integer(1), "label": .string("שלום")])))
        let sibling = fixture.sibling()
        try HanlinNativePresentationExecutor.cancel(sibling, store: fixture.store)
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.prepare(sibling, store: fixture.store)
        }
    }

    @Test("Share output does not alter the translation, keyboard or notification effect contract")
    func shareOutputAdmission() throws {
        let fixture = try Fixture(kind: .share)
        defer { fixture.remove() }
        var effect = HanlinNativePresentationEffect()
        effect.output = .null
        try effect.validate(for: fixture.request)
        for kind in [HanlinNativePresentationKind.translationUI, .keyboard, .notificationUI] {
            let request = HanlinNativePresentationRequest(identity: fixture.request.identity, kind: kind)
            #expect(throws: HanlinNativePresentationError.self) { try effect.validate(for: request) }
        }
    }

    @Test("The original ordinary-JSON adapter preserves output types and tagged persistence")
    func ordinaryOutputCodec() throws {
        let samples: [HanlinValue] = [
            .null, .bool(true), .bool(false), .integer(Int64.max),
            .integer(9_007_199_254_740_993), .string("שלום"),
            .object(["nested": .array([.null, .bool(true), .integer(-42)])])
        ]
        for output in samples {
            var effect = HanlinNativePresentationEffect()
            effect.output = output
            let data = try JSONEncoder().encode(effect)
            let plain = try HanlinJSONValue.decodeCanonicalJSON(data)
            guard case .object(let members) = plain else {
                Issue.record("Effect was not an ordinary JSON object")
                continue
            }
            let expected = try output.jsonValue()
            #expect(members["output"] == expected)
            let decoded = try JSONDecoder().decode(HanlinNativePresentationEffect.self, from: data)
            #expect(decoded.output == output)
            // Persisted native values keep their original tagged representation.
            let tagged = try JSONEncoder().encode(output)
            let persisted = try JSONDecoder().decode(HanlinValue.self, from: tagged)
            #expect(persisted == output)
        }
    }

    private func command(_ execution: HanlinNativePresentationExecution,
                         nonce: String) throws -> HanlinWidgetActionCommand {
        guard case let .expo(_, context) = execution.prepared else { throw HanlinNativePresentationError.invalidState }
        let action = HanlinWidgetActionCommand(context: context, actionID: "choose", nonce: nonce)
        return try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: JSONEncoder().encode(action))
    }

    private struct Fixture {
        let root: URL
        let store: HanlinScriptExtensionStore
        let request: HanlinNativePresentationRequest

        init(output: String? = #"{count: count, label: "שלום"}"#,
             confirmed: Bool = true, script: String? = nil, kind: HanlinNativePresentationKind = .snippet) throws {
            root = FileManager.default.temporaryDirectory.appending(path: "hanlin-snippet-confirmation-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            store = .init(root: root)
            let identity = HanlinScriptExtensionIdentity(
                installedPackageID: try .init(validating: "installed.snippet.confirmation"),
                packageID: try .init(validating: "package.snippet.confirmation"),
                generation: 1, entrypointID: "panel")
            request = .init(identity: identity, kind: kind, actionName: "present",
                requiresConfirmation: confirmed ? true : nil)
            let engine: HanlinWidgetEngine = script == nil ? .expo : .scriptwidget
            let effect = output.map { ", __hanlinPresentationEffect: { output: " + $0 + " }" } ?? ""
            let javaScript = script.map {
                "async function $main() { " + $0
                    + " $render(ScriptWidget.createElement('text', {}, 'Result')); }"
            } ?? """
            (props, environment) => React.createElement(VStack, {},
              React.createElement(Button, { target: "choose", onPress: () => {
                const count = (props.count || 0) + 1;
                return { ...props, count: count\(effect) };
              }}, React.createElement(Text, {}, "בחירה")),
              React.createElement(Text, {}, String(props.count || 0))
            )
            """
            let program = HanlinWidgetProgram(engine: engine,
                sourceSHA256: String(repeating: "a", count: 64), compilerSHA256: String(repeating: "b", count: 64),
                javaScript: javaScript, actions: script == nil ? [.init(id: "choose", kind: .expoCallback)] : [],
                families: ["systemLarge"])
            let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
                installedPackageID: identity.installedPackageID, generation: identity.generation)
            try store.save(.init(schemaVersion: 2, generatedAt: .now,
                intentEntities: [.init(identity: identity, id: "present", displayName: "Confirmed snippet",
                    nativePresentation: .init(engine: engine, programRef: artifact.ref, programSHA256: artifact.sha256))]))
        }

        func prepare(action: HanlinWidgetActionCommand? = nil) throws -> HanlinNativePresentationExecution {
            try HanlinNativePresentationExecutor.prepare(request, store: store, action: action)
        }

        func sibling() -> HanlinNativePresentationRequest {
            .init(identity: request.identity, kind: request.kind, actionName: request.actionName, requiresConfirmation: true)
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}
