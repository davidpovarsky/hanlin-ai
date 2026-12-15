#if canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
@testable import HanlinMiniAppShareUI
import Testing

@MainActor
@Suite("Native Share session confirmation and cancellation", .serialized)
struct HanlinMiniAppShareSessionTests {
    @Test func confirmationRequiresAnExplicitOutputAndTheLoadingAcknowledgement() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        let initial = try fixture.prepare()
        let generation = session.generation
        #expect(!initial.hasOutput)
        session.received(initial, generation: generation)
        session.loadingChanged(false, generation: generation)
        #expect(session.revision == nil && !session.canConfirm)

        let updated = try fixture.choose(initial, nonce: "choose")
        #expect(updated.hasOutput)
        session.loadingChanged(true, generation: generation)
        session.received(updated, generation: generation)
        #expect(session.revision == updated.revision)
        #expect(!session.canConfirm, "A result must not enable Done while its render is still loading.")
        session.loadingChanged(false, generation: generation)
        #expect(session.canConfirm)
        session.loadingChanged(true, generation: generation)
        #expect(session.revision == nil && !session.canConfirm)
        await session.cancel()
    }

    @Test func refreshRejectsCallbacksFromTheReplacedViewGeneration() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        let updated = try fixture.choose(fixture.prepare(), nonce: "first")
        ready(session, execution: updated)
        let previous = session.generation
        session.refresh()
        #expect(session.generation != previous)
        #expect(session.isLoading && session.revision == nil && !session.canConfirm)

        session.received(updated, generation: previous)
        session.loadingChanged(false, generation: previous)
        #expect(session.isLoading && session.revision == nil && !session.canConfirm)
        let current = try fixture.prepare()
        session.received(current, generation: session.generation)
        #expect(!session.canConfirm)
        session.loadingChanged(false, generation: session.generation)
        #expect(session.canConfirm && session.revision == current.revision)
        await session.cancel()
    }

    @Test(arguments: [false, true])
    func confirmedOutputIsDurableBeforeTheSessionReturns(explicitNull: Bool) async throws {
        let fixture = try Fixture(output: explicitNull ? "null" : #"{count: count, label: "שלום"}"#)
        defer { fixture.remove() }
        let session = fixture.session()
        let updated = try fixture.choose(fixture.prepare(), nonce: "choose")
        ready(session, execution: updated)
        try #require(session.canConfirm)

        let output = try await session.wait {
            session.confirm()
            session.confirm() // A second tap cannot create another terminal result.
        }
        let expected = explicitNull ? HanlinValue.null :
            .object(["count": .integer(1), "label": .string("שלום")])
        #expect(output == expected)
        #expect(session.isClosing && !session.canConfirm && session.revision == nil)
        let reopened = HanlinScriptExtensionStore(root: fixture.root)
        #expect(try HanlinNativePresentationExecutor.confirm(
            fixture.request, revision: updated.revision, store: reopened) == expected)

        await session.cancel()
        session.received(updated, generation: session.generation)
        session.loadingChanged(false, generation: session.generation)
        #expect(!session.canConfirm && session.revision == nil)
        let retained = try await session.wait {
            Issue.record("A completed session presented another interface.")
        }
        #expect(retained == expected)
        #expect(try HanlinNativePresentationExecutor.confirm(
            fixture.request, revision: updated.revision, store: reopened) == expected)
    }

    @Test func cancellationBeforeWaitPersistsATombstoneAndNeverPresents() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        await session.cancel()
        await session.cancel()
        #expect(session.isClosing && !session.canConfirm)
        await #expect(throws: CancellationError.self) {
            try await session.wait {
                Issue.record("An already-cancelled session presented its interface.")
            }
        }
        do {
            _ = try fixture.prepare()
            Issue.record("A delayed render resurrected a cancelled Share session.")
        } catch HanlinNativePresentationError.sessionEnded {}
    }

    @Test func cancellationWhilePresentingSealsTheSessionBeforeWaitReturns() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        await #expect(throws: CancellationError.self) {
            try await session.wait { throw CancellationError() }
        }
        #expect(session.isClosing && !session.canConfirm)
        // The original tombstone must already exist when wait resumes. A
        // detached cancellation that runs later cannot satisfy this invariant.
        do {
            _ = try fixture.prepare()
            Issue.record("Wait returned before cancellation sealed the native session.")
        } catch HanlinNativePresentationError.sessionEnded {}
    }

    @Test func cancellationAfterOutputRejectsLateCallbacksAndConfirmation() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        let updated = try fixture.choose(fixture.prepare(), nonce: "choose")
        ready(session, execution: updated)
        try #require(session.canConfirm)
        let generation = session.generation

        await session.cancel()
        session.received(updated, generation: generation)
        session.loadingChanged(false, generation: generation)
        session.confirm()
        session.refresh()
        #expect(session.isClosing && session.revision == nil && !session.canConfirm)
        #expect(session.generation == generation)
        await #expect(throws: CancellationError.self) {
            try await session.wait {
                Issue.record("Cancellation must finish before a later consumer can present.")
            }
        }
        do {
            _ = try HanlinNativePresentationExecutor.confirm(
                fixture.request, revision: updated.revision, store: fixture.store)
            Issue.record("Cancelled output was returned as a confirmed result.")
        } catch HanlinNativePresentationError.sessionEnded {}
    }

    @Test func aFailedCancellationWriteIsReportedAsFailureRatherThanCancellation() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        // Use a real filesystem failure in the original presentation path. Do
        // not substitute a mock store or convert the error into cancellation.
        let blocked = fixture.root.appending(path: "Packages", directoryHint: .isDirectory)
            .appending(path: fixture.request.identity.installedPackageID.rawValue, directoryHint: .isDirectory)
            .appending(path: "generations/1/presentations")
        try FileManager.default.createDirectory(at: blocked.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let blocker = Data("original test obstruction".utf8)
        try blocker.write(to: blocked)
        let session = fixture.session()
        await session.cancel()
        #expect(session.isClosing && !session.canConfirm)
        do {
            _ = try await session.wait {
                Issue.record("A failed cancellation must not present a new interface.")
            }
            Issue.record("A cancellation persistence failure returned a successful value.")
        } catch {
            #expect(!(error is CancellationError))
            #expect(error is CocoaError)
        }
        #expect(try Data(contentsOf: blocked) == blocker)
    }

    @Test func aStaleConfirmationMustRefreshBeforeReturningTheNewRevision() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        let first = try fixture.choose(fixture.prepare(), nonce: "first")
        ready(session, execution: first)
        try #require(session.canConfirm)
        // Another acknowledged action advances the original durable session;
        // the UI still displays the earlier revision and must not confirm it.
        let second = try fixture.choose(first, nonce: "second")
        #expect(second.revision > first.revision)
        session.confirm()
        try await waitUntil { session.errorMessage != nil }
        #expect(!session.isConfirming && !session.canConfirm && session.revision == nil)
        #expect(!session.isClosing, "A stale confirmation remains recoverable, never successful.")

        let previousGeneration = session.generation
        session.refresh()
        #expect(session.errorMessage == nil && session.isLoading)
        session.received(first, generation: previousGeneration)
        session.loadingChanged(false, generation: previousGeneration)
        #expect(session.revision == nil && session.isLoading)
        let reopened = try fixture.prepare()
        #expect(reopened.revision == second.revision)
        ready(session, execution: reopened)
        try #require(session.canConfirm)
        let output = try await session.wait { session.confirm() }
        #expect(output == .object(["count": .integer(2), "label": .string("שלום")]))
        #expect(try HanlinNativePresentationExecutor.confirm(
            fixture.request, revision: second.revision, store: fixture.store) == output)
    }

    @Test func aPresentationFailureCannotBecomeAResultOrPresentTwice() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let session = fixture.session()
        await #expect(throws: FixtureError.presentationUnavailable) {
            try await session.wait { throw FixtureError.presentationUnavailable }
        }
        #expect(session.isClosing && !session.canConfirm)
        session.loadingChanged(false, generation: session.generation)
        session.refresh()
        await #expect(throws: FixtureError.presentationUnavailable) {
            try await session.wait { Issue.record("A failed session presented again.") }
        }
    }

    @Test(arguments: [false, true])
    func publicPresenterDrainsSceneOrAuthorityFailureBeforeReturning(denyBeforePresentation: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var presentations = 0
        var endingInputCalls = 0
        await #expect(throws: FixtureError.presentationUnavailable) {
            try await HanlinMiniAppSharePresentation.present(
                request: fixture.request, store: fixture.store,
                presenting: { _ in
                    presentations += 1
                    throw FixtureError.presentationUnavailable
                },
                endingInput: { endingInputCalls += 1 },
                validateCurrent: {
                    if denyBeforePresentation { throw FixtureError.presentationUnavailable }
                }
            )
        }
        #expect(presentations == (denyBeforePresentation ? 0 : 1))
        #expect(endingInputCalls == 0)
        do {
            _ = try fixture.prepare()
            Issue.record("The scene callable returned before its original cancellation was durable.")
        } catch HanlinNativePresentationError.sessionEnded {}
    }

    @Test func publicPresenterAwaitsCancellationBeforeItsFirstPresentation() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var presentations = 0
        let operation = Task { @MainActor in
            try await HanlinMiniAppSharePresentation.present(
                request: fixture.request, store: fixture.store,
                presenting: { _ in presentations += 1 },
                endingInput: {}
            )
        }
        // This actor has not yielded, so cancellation precedes the callable's entry.
        operation.cancel()
        await #expect(throws: CancellationError.self) { try await operation.value }
        #expect(presentations == 0)
        do {
            _ = try fixture.prepare()
            Issue.record("A cancelled public presentation left its original session reusable.")
        } catch HanlinNativePresentationError.sessionEnded {}
    }

    @Test func publicPresenterJoinsCancellationAfterScenePresentation() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var presentations = 0
        let operation = Task { @MainActor in
            try await HanlinMiniAppSharePresentation.present(
                request: fixture.request, store: fixture.store,
                presenting: { _ in presentations += 1 },
                endingInput: {}
            )
        }
        try await waitUntil { presentations == 1 }
        operation.cancel()
        await #expect(throws: CancellationError.self) { try await operation.value }
        #expect(presentations == 1)
        do {
            _ = try fixture.prepare()
            Issue.record("The public presentation returned before its cancelled session was sealed.")
        } catch HanlinNativePresentationError.sessionEnded {}
    }

    private func ready(_ session: HanlinMiniAppShareSession,
                       execution: HanlinNativePresentationExecution) {
        let generation = session.generation
        session.loadingChanged(true, generation: generation)
        session.received(execution, generation: generation)
        session.loadingChanged(false, generation: generation)
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !predicate() {
            guard clock.now < deadline else { throw FixtureError.timedOut }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private enum FixtureError: Error, Equatable {
        case presentationUnavailable, timedOut
    }

    private struct Fixture {
        let root: URL
        let store: HanlinScriptExtensionStore
        let request: HanlinNativePresentationRequest

        init(output: String = #"{count: count, label: "שלום"}"#) throws {
            root = FileManager.default.temporaryDirectory
                .appending(path: "hanlin-share-session-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            store = .init(root: root)
            let identity = HanlinScriptExtensionIdentity(
                installedPackageID: try .init(validating: "installed.share.session"),
                packageID: try .init(validating: "package.share.session"),
                generation: 1, entrypointID: "panel")
            request = .init(identity: identity, kind: .share, actionName: "present",
                            requiresConfirmation: true)
            let program = HanlinWidgetProgram(engine: .expo,
                sourceSHA256: String(repeating: "a", count: 64),
                compilerSHA256: String(repeating: "b", count: 64),
                javaScript: """
                (props, environment) => React.createElement(VStack, {},
                  React.createElement(Button, { target: "choose", onPress: () => {
                    const count = (props.count || 0) + 1;
                    return { ...props, count: count,
                      __hanlinPresentationEffect: { output: \(output) } };
                  }}, React.createElement(Text, {}, "בחירה")),
                  React.createElement(Text, {}, String(props.count || 0))
                )
                """,
                actions: [.init(id: "choose", kind: .expoCallback)],
                families: ["systemLarge"])
            let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
                installedPackageID: identity.installedPackageID, generation: identity.generation)
            try store.save(.init(schemaVersion: 2, generatedAt: .now,
                intentEntities: [.init(identity: identity, id: "present", displayName: "Native Share test",
                    nativePresentation: .init(engine: .expo, programRef: artifact.ref,
                                              programSHA256: artifact.sha256))]))
        }

        @MainActor func session() -> HanlinMiniAppShareSession {
            .init(request: request, store: store)
        }

        func prepare() throws -> HanlinNativePresentationExecution {
            try HanlinNativePresentationExecutor.prepare(request, store: store)
        }

        func choose(_ execution: HanlinNativePresentationExecution,
                    nonce: String) throws -> HanlinNativePresentationExecution {
            guard case let .expo(_, context) = execution.prepared else {
                throw HanlinNativePresentationError.invalidState
            }
            return try HanlinNativePresentationExecutor.prepare(request, store: store,
                action: .init(context: context, actionID: "choose", nonce: nonce))
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}
#endif
