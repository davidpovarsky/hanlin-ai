import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
@testable import HanlinScriptExtensions
import Testing

@Suite("Original ScriptWidget caller cancellation", .serialized)
struct HanlinScriptWidgetCallerCancellationTests {
    @Test("Cancelling an unresolved JSC Promise promptly releases the original shared store")
    func pendingPromiseCancellationReleasesSharedStore() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        _ = try fixture.prepare()
        let originalState = try Data(contentsOf: fixture.stateFile())
        let store = fixture.store
        let nativeRoot = fixture.root.appending(path: "CallerRuntime")
        let limits = try HanlinScriptExecutionLimits(timeoutMilliseconds: 2_000)
        let pendingProgram = Self.program("""
            const JSCPromise = (async () => {})().constructor;
            await new JSCPromise(() => {});
            $render(ScriptWidget.createElement("text", {}, "unexpected completion"));
            """)
        let entered = CallerCancellationObservation()
        let pending = Task.detached {
            defer { entered.finish() }
            return try store.withLock {
                entered.enter()
                return try HanlinScriptWidgetRuntime.shared.run(program: pendingProgram,
                    values: [:], environment: [:], nativeRoot: nativeRoot,
                    nativeIdentity: "original-caller-cancellation", limits: limits)
            }
        }
        defer { pending.cancel() }
        try await entered.waitUntilEntered()
        // The real program has no Promise resolver. The caller's existing 2 s
        // limit bounds the baseline; there is no product timeout or fake timer.
        try await Task.sleep(for: .milliseconds(100))
        if entered.isFinished {
            _ = try await pending.value
            Issue.record("The pending original runtime completed before cancellation.")
            return
        }

        let siblingRequest = HanlinNativePresentationRequest(identity: fixture.request.identity,
            kind: .notificationUI, sessionID: UUID())
        let siblingObservation = CallerCancellationObservation()
        let sibling = Task.detached {
            siblingObservation.enter()
            defer { siblingObservation.finish() }
            return try HanlinNativePresentationExecutor.prepare(siblingRequest, store: store)
        }
        defer { sibling.cancel() }
        try await siblingObservation.waitUntilEntered()
        try await Task.sleep(for: .milliseconds(20))
        try #require(!siblingObservation.isFinished,
            "The independent original executor must actually wait for the same Store lock.")

        let cancelledAt = ContinuousClock.now
        pending.cancel()
        switch await pending.result {
        case .success:
            Issue.record("A cancelled unresolved Promise returned success.")
        case let .failure(error):
            #expect(error is CancellationError, "Task cancellation must retain its exact error.")
        }
        #expect(cancelledAt.duration(to: .now) < .seconds(1),
            "Cancellation must return before the caller-selected two-second deadline.")
        let independent = try await sibling.value
        #expect(cancelledAt.duration(to: .now) < .seconds(1),
            "Cancellation must release the actual Store lock for the independent executor.")
        try expectCount(independent, 0)
        #expect(try Data(contentsOf: fixture.stateFile()) == originalState,
            "The existing independent native presentation state must remain byte-identical.")

        // Reuse this original native root/identity after cleanup, without
        // replacing its engine/session/storage or reconstructing the store.
        let recovered = try HanlinScriptWidgetRuntime.shared.run(program: Self.program("""
            await (async () => {})();
            $storage.set("commits", ($storage.get("commits") || 0) + 1);
            $render(ScriptWidget.createElement("text", {}, String($storage.get("commits"))));
            """), values: [:], environment: [:], nativeRoot: nativeRoot,
            nativeIdentity: "original-caller-cancellation")
        #expect(recovered.node.children == [.value(.string("1"))])
        #expect(recovered.values["commits"] == .integer(1))
    }

    @Test("An uncancelled original executor action still commits and reopens its real result")
    func uncancelledOriginalExecutorCommitsNormally() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let initial = try fixture.prepare()
        let command = try fixture.command(initial, nonce: "successful-original-action")
        let request = fixture.request, store = fixture.store
        let worker = Task.detached {
            try HanlinNativePresentationExecutor.prepare(request, store: store, action: command)
        }
        let result = try await worker.value
        try expectCount(result, 1)
        try expectCount(fixture.prepare(), 1)
        try expectCount(fixture.prepare(action: command), 1)
    }

    private static func program(_ body: String) -> HanlinWidgetProgram {
        .init(engine: .scriptwidget, sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: "async function $main() { " + body + " }",
            actions: [], families: ["systemLarge"])
    }

    private func expectCount(_ execution: HanlinNativePresentationExecution, _ expected: Int) throws {
        guard case let .scriptwidget(node, _) = execution.prepared else {
            throw HanlinNativePresentationError.unavailable
        }
        #expect(node.children == [.value(.string(String(expected)))])
    }

    private struct Fixture: Sendable {
        let root: URL
        let store: HanlinScriptExtensionStore
        let request: HanlinNativePresentationRequest

        init() throws {
            root = FileManager.default.temporaryDirectory
                .appending(path: "hanlin-widget-caller-cancellation-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            store = HanlinScriptExtensionStore(root: root)
            let identity = HanlinScriptExtensionIdentity(
                installedPackageID: try .init(validating: "installed.widget.cancellation"),
                packageID: try .init(validating: "package.widget.cancellation"),
                generation: 1, entrypointID: "panel")
            request = .init(identity: identity, kind: .notificationUI)
            let program = HanlinWidgetProgram(engine: .scriptwidget,
                sourceSHA256: String(repeating: "a", count: 64), compilerSHA256: String(repeating: "b", count: 64),
                javaScript: """
                async function $main() {
                  if (__hanlinAction === "work") {
                    await (async () => {})();
                    $storage.set("commits", ($storage.get("commits") || 0) + 1);
                  }
                  $render(ScriptWidget.createElement("text", {}, String($storage.get("commits") || 0)));
                }
                """,
                actions: [.init(id: "work", kind: .function, handler: "work")],
                families: ["systemLarge"])
            let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
                installedPackageID: identity.installedPackageID, generation: identity.generation)
            try store.save(.init(schemaVersion: 2, generatedAt: .now, nativePresentations: [
                .init(identity: identity, displayName: "Original caller cancellation",
                    kind: .notificationUI, nativePresentation: .init(engine: .scriptwidget,
                        programRef: artifact.ref, programSHA256: artifact.sha256))
            ]))
        }

        func prepare(action: HanlinWidgetActionCommand? = nil) throws -> HanlinNativePresentationExecution {
            try HanlinNativePresentationExecutor.prepare(request, store: store, action: action)
        }

        func command(_ result: HanlinNativePresentationExecution, nonce: String) throws -> HanlinWidgetActionCommand {
            guard case let .scriptwidget(_, context) = result.prepared else {
                throw HanlinNativePresentationError.unavailable
            }
            let command = HanlinWidgetActionCommand(context: context, actionID: "work", nonce: nonce)
            return try JSONDecoder().decode(HanlinWidgetActionCommand.self, from: JSONEncoder().encode(command))
        }

        func stateFile() throws -> URL {
            let entries = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])
            let matches = (entries?.allObjects as? [URL] ?? []).filter {
                $0.lastPathComponent == request.sessionID.uuidString + ".json"
            }
            guard matches.count == 1, let path = matches.first else {
                throw HanlinNativePresentationError.invalidState
            }
            return path
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}

private final class CallerCancellationObservation: @unchecked Sendable {
    private let lock = NSLock()
    private var entered = false
    private var finished = false
    func enter() { lock.withLock { entered = true } }
    func finish() { lock.withLock { finished = true } }
    var isFinished: Bool { lock.withLock { finished } }

    func waitUntilEntered() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(1))
        while !lock.withLock({ entered }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        guard lock.withLock({ entered }) else {
            throw NSError(domain: "CallerCancellationObservation", code: 1)
        }
    }
}
