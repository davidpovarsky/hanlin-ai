import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing

@Suite("Original Expo toggles in native presentations", .serialized)
struct HanlinExpoNativePresentationToggleTests {
    private static let kinds: [HanlinNativePresentationKind] = [.snippet, .translationUI, .keyboard, .notificationUI]

    @Test("The intended Boolean reaches the original Expo callback and survives replay and reopen",
          arguments: kinds)
    func intendedValuePersistsWithoutInvertingRetries(kind: HanlinNativePresentationKind) throws {
        let fixture = try Fixture(kind: kind)
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        try expect(initial, enabled: false, changes: 0, presses: 0)

        let first = try command(initial, action: "switch", nonce: "set-on", desired: true)
        let on = try fixture.prepare(action: first)
        try expect(on, enabled: true, changes: 1, presses: 0)

        // SetValueIntent supplies the intended state; a second true is not a toggle-off.
        let second = try command(on, action: "switch", nonce: "set-on-again", desired: true)
        let stillOn = try fixture.prepare(action: second)
        try expect(stillOn, enabled: true, changes: 2, presses: 0)
        try expect(fixture.prepare(action: second), enabled: true, changes: 2, presses: 0)

        // A new store object must recover the committed session without rerunning the callback.
        let reopened = try HanlinNativePresentationExecutor.prepare(fixture.request,
            store: HanlinScriptExtensionStore(root: fixture.root))
        try expect(reopened, enabled: true, changes: 2, presses: 0)
        let off = try command(reopened, action: "switch", nonce: "set-off", desired: false)
        try expect(fixture.prepare(action: off), enabled: false, changes: 3, presses: 0)

        // Two presentations of the same installed program keep independent session state.
        let sibling = HanlinNativePresentationRequest(identity: fixture.request.identity, kind: kind,
            sessionID: UUID(), actionName: fixture.request.actionName, keyboard: fixture.request.keyboard)
        let separate = try HanlinNativePresentationExecutor.prepare(sibling, store: fixture.store)
        try expect(separate, enabled: false, changes: 0, presses: 0)
    }

    @Test("Ordinary Expo buttons retain their callback and durable replay protection",
          arguments: kinds)
    func buttonsKeepTheOriginalPressPath(kind: HanlinNativePresentationKind) throws {
        let fixture = try Fixture(kind: kind)
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        let first = try command(initial, action: "bump", nonce: "press-once")
        try expect(fixture.prepare(action: first), enabled: false, changes: 0, presses: 1)
        try expect(fixture.prepare(action: first), enabled: false, changes: 0, presses: 1)
        let current = try fixture.prepare()
        let second = try command(current, action: "bump", nonce: "press-twice")
        try expect(fixture.prepare(action: second), enabled: false, changes: 0, presses: 2)

        let undeclared = try command(current, action: "missing", nonce: "not-declared")
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare(action: undeclared) }
        try expect(fixture.prepare(), enabled: false, changes: 0, presses: 2)
    }

    @Test("Confirmed toggles retain exact Boolean results, revision fences and session isolation",
          arguments: [false, true])
    func confirmedTogglesPreserveExactSelectionAndSessionBoundaries(desiredValue: Bool) throws {
        let fixture = try Fixture(kind: .snippet, confirmed: true)
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        try expect(initial, enabled: false, changes: 0, presses: 0)
        #expect(!initial.hasOutput)

        let first = try command(initial, action: "switch", nonce: "confirmed-first", desired: desiredValue)
        let changed = try fixture.prepare(action: first)
        try expect(changed, enabled: desiredValue, changes: 1, presses: 0)
        #expect(changed.hasOutput)
        #expect(changed.revision == initial.revision + 1)

        // A new event sets the same intended value; it must not invert the selection.
        let second = try command(changed, action: "switch", nonce: "confirmed-second", desired: desiredValue)
        let current = try fixture.prepare(action: second)
        try expect(current, enabled: desiredValue, changes: 2, presses: 0)
        #expect(current.revision == changed.revision + 1)
        let committedBytes = try fixture.stateData()

        // An acknowledged old nonce keeps the latest state even though its revision is older.
        let replay = try fixture.prepare(action: first)
        try expect(replay, enabled: desiredValue, changes: 2, presses: 0)
        #expect(replay.revision == current.revision)
        #expect(try fixture.stateData() == committedBytes)
        let reopened = try HanlinNativePresentationExecutor.prepare(fixture.request,
            store: .init(root: fixture.root))
        try expect(reopened, enabled: desiredValue, changes: 2, presses: 0)
        #expect(reopened.revision == current.revision)
        #expect(reopened.hasOutput)
        #expect(try fixture.stateData() == committedBytes)

        let stale = try command(changed, action: "switch", nonce: "stale-new-event", desired: !desiredValue)
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare(action: stale) }
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.confirm(fixture.request,
                revision: changed.revision, store: fixture.store)
        }
        #expect(try fixture.stateData() == committedBytes)

        let expected: HanlinValue = .object(["selected": .bool(desiredValue)])
        let output = try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: reopened.revision, store: .init(root: fixture.root))
        #expect(output == expected)
        #expect(String(decoding: try HanlinShortcutValueCodec.encodeJSON(output), as: UTF8.self)
            == (desiredValue ? #"{"selected":true}"# : #"{"selected":false}"#))
        let confirmedBytes = try fixture.stateData()
        let late = try command(reopened, action: "switch", nonce: "after-confirmation", desired: !desiredValue)
        #expect(throws: HanlinNativePresentationError.self) { _ = try fixture.prepare(action: late) }
        try HanlinNativePresentationExecutor.cancel(fixture.request, store: fixture.store)
        #expect(try HanlinNativePresentationExecutor.confirm(fixture.request,
            revision: reopened.revision, store: fixture.store) == expected)
        #expect(try fixture.stateData() == confirmedBytes)

        let cancelled = try Fixture(kind: .snippet, confirmed: true)
        defer { cancelled.remove() }
        let cancelInitial = try cancelled.prepare()
        let cancelDraft = try cancelled.prepare(action:
            command(cancelInitial, action: "switch", nonce: "before-cancel", desired: !desiredValue))
        try expect(cancelDraft, enabled: !desiredValue, changes: 1, presses: 0)
        #expect(cancelDraft.hasOutput)
        let pending = try command(cancelDraft, action: "switch", nonce: "after-cancel", desired: desiredValue)
        try HanlinNativePresentationExecutor.cancel(cancelled.request, store: cancelled.store)
        let cancelledBytes = try cancelled.stateData()
        #expect(throws: HanlinNativePresentationError.self) { _ = try cancelled.prepare(action: pending) }
        #expect(throws: HanlinNativePresentationError.self) {
            _ = try HanlinNativePresentationExecutor.confirm(cancelled.request,
                revision: cancelDraft.revision, store: cancelled.store)
        }
        #expect(try cancelled.stateData() == cancelledBytes)

        // A distinct confirmed session of the same installed program remains usable.
        let sibling = HanlinNativePresentationRequest(identity: cancelled.request.identity, kind: .snippet,
            actionName: cancelled.request.actionName, requiresConfirmation: true)
        let separate = try HanlinNativePresentationExecutor.prepare(sibling, store: cancelled.store)
        try expect(separate, enabled: false, changes: 0, presses: 0)
        #expect(!separate.hasOutput)
        let selected = try HanlinNativePresentationExecutor.prepare(sibling, store: cancelled.store,
            action: command(separate, action: "switch", nonce: "sibling-selection", desired: desiredValue))
        try expect(selected, enabled: desiredValue, changes: 1, presses: 0)
        #expect(try HanlinNativePresentationExecutor.confirm(sibling,
            revision: selected.revision, store: cancelled.store) == expected)
        #expect(try cancelled.stateData() == cancelledBytes)
    }

    private func command(_ execution: HanlinNativePresentationExecution, action: String,
                         nonce: String, desired: Bool? = nil) throws -> HanlinWidgetActionCommand {
        guard case let .expo(_, context) = execution.prepared else {
            throw HanlinNativePresentationError.unavailable
        }
        let command = HanlinWidgetActionCommand(context: context, actionID: action,
            nonce: nonce, desiredValue: desired)
        // Exercise the same Codable command boundary used by native presentation intents.
        return try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: JSONEncoder().encode(command))
    }

    private func expect(_ execution: HanlinNativePresentationExecution, enabled: Bool,
                        changes: Int, presses: Int) throws {
        guard case let .expo(node, _) = execution.prepared else {
            throw HanlinNativePresentationError.unavailable
        }
        func nodes(_ value: Any) -> [[String: Any]] {
            if let array = value as? [Any] { return array.flatMap(nodes) }
            guard let object = value as? [String: Any] else { return [] }
            return [object] + object.values.flatMap(nodes)
        }
        let rendered = nodes(node.toAny())
        let toggle = try #require(rendered.first { $0["type"] as? String == "ToggleView" })
        let props = try #require(toggle["props"] as? [String: Any])
        #expect(props["target"] as? String == "switch")
        #expect(props["isOn"] as? Bool == enabled)
        let texts = rendered.compactMap { node -> String? in
            guard node["type"] as? String == "TextView" else { return nil }
            return (node["props"] as? [String: Any])?["text"] as? String
        }
        #expect(texts.contains("counts:\(changes):\(presses)"))
    }

    private struct Fixture {
        let root: URL
        let store: HanlinScriptExtensionStore
        let request: HanlinNativePresentationRequest

        init(kind: HanlinNativePresentationKind, confirmed: Bool = false) throws {
            root = FileManager.default.temporaryDirectory
                .appending(path: "hanlin-expo-presentation-toggle-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            store = HanlinScriptExtensionStore(root: root)
            let identity = HanlinScriptExtensionIdentity(
                installedPackageID: try .init(validating: "installed.expo.presentation.toggle"),
                packageID: try .init(validating: "package.expo.presentation.toggle"),
                generation: 1, entrypointID: "panel")
            request = .init(identity: identity, kind: kind, actionName: kind == .snippet ? "present" : nil,
                keyboard: kind == .keyboard ? .init(hasFullAccess: false) : nil,
                requiresConfirmation: confirmed ? true : nil)
            let confirmationOutput = confirmed
                ? ", __hanlinPresentationEffect: { output: { selected: value } }" : ""
            let program = HanlinWidgetProgram(engine: .expo,
                sourceSHA256: String(repeating: "a", count: 64), compilerSHA256: String(repeating: "b", count: 64),
                javaScript: """
                (props, environment) => React.createElement(VStack, {},
                  React.createElement(Toggle, {
                    target: "switch",
                    isOn: props.enabled === true,
                    onIsOnChange: value => ({
                      ...props, enabled: value, changes: (props.changes || 0) + 1\(confirmationOutput)
                    })
                  }, React.createElement(Text, {}, "מתג")),
                  React.createElement(Button, {
                    target: "bump",
                    onPress: () => ({ ...props, presses: (props.presses || 0) + 1 })
                  }, React.createElement(Text, {}, "לחצן")),
                  React.createElement(Text, {}, "counts:" + (props.changes || 0) + ":" + (props.presses || 0))
                )
                """,
                actions: [.init(id: "switch", kind: .expoCallback), .init(id: "bump", kind: .expoCallback)],
                families: ["systemLarge"])
            let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
                installedPackageID: identity.installedPackageID, generation: identity.generation)
            let descriptor = HanlinNativePresentationDescriptor(engine: .expo,
                programRef: artifact.ref, programSHA256: artifact.sha256)
            try store.save(.init(schemaVersion: 2, generatedAt: .now,
                intentEntities: [.init(identity: identity, id: "present", displayName: "Expo snippet",
                    nativePresentation: descriptor)],
                translationApps: [.init(identity: identity, appID: "expo.presentation.toggle",
                    displayName: "Expo translation", entrypointID: "panel", nativePresentation: descriptor)],
                nativePresentations: [
                    .init(identity: identity, displayName: "Expo keyboard", kind: .keyboard, nativePresentation: descriptor),
                    .init(identity: identity, displayName: "Expo notification", kind: .notificationUI, nativePresentation: descriptor)
                ]))
        }

        func stateData() throws -> Data {
            let files = try #require(FileManager.default.enumerator(at: root,
                includingPropertiesForKeys: nil)?.allObjects as? [URL])
            let url = try #require(files.first { $0.lastPathComponent == request.sessionID.uuidString + ".json" })
            return try Data(contentsOf: url)
        }

        func prepare(action: HanlinWidgetActionCommand? = nil) throws -> HanlinNativePresentationExecution {
            try HanlinNativePresentationExecutor.prepare(request, store: store, action: action)
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}
