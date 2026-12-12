import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing
@testable import HanlinTextStudioMiniApp
#if canImport(SwiftUI) && canImport(Combine) && (canImport(UIKit) || canImport(AppKit))
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Uses the actual native text view, original instance session/store and Core
/// facade. The owner records calls and returns a supplied next draft; it performs
/// no native document CAS, disk save, renderer replacement or receipt encoding.
@MainActor
@Suite("Text Studio programmatic native input")
struct TextStudioInstanceInputTests {
    @Test func programmaticDraftSurvivesImmediateNativeDrain() async throws {
        let owner = try Owner(draft: "A: the original native text")
        let context = try HanlinMiniAppInstanceContext(access: owner)
        let session = try NativeAppTextStudioInstanceSession(instance: context, snapshot: owner.snapshot)
        let view = try makeEnteredView(session)
        defer {
            session.revoke()
            view.delegate = nil
        }
        let epoch = try #require(session.store.instanceInputEpoch)
        let replacements = [
            "A sample selected by the original action",
            "A replacement result: שלום e\u{301}",
            ""
        ]
        for replacement in replacements {
            let previous = owner.snapshot
            let previousCount = owner.mutations.count
            owner.nextPayload = try NativeAppTextStudioInstancePayload.initialState(draft: replacement)

            #expect(session.store.performInputAction(expected: epoch) {
                session.store.draft = replacement
            })
            // Do not run updateUIView/updateNSView or await a SwiftUI render.
            // The real endpoint must already agree when the action returns.
            #expect(nativeText(view).utf8.elementsEqual(replacement.utf8))
            #expect(session.store.draft.utf8.elementsEqual(replacement.utf8))
            try await session.commitPendingChanges()

            #expect(owner.mutations.count == previousCount + 1)
            let mutation = try #require(owner.mutations.last)
            #expect(mutation.expected.identity == previous.identity)
            #expect(mutation.expected.nativeReference == previous.nativeReference)
            #expect(mutation.expected.payload == previous.payload)
            #expect(mutation.replacementPayload == owner.nextPayload)
            #expect(session.snapshot.payload == owner.nextPayload)
            #expect(nativeText(view).utf8.elementsEqual(replacement.utf8))
            #expect(session.store.draft.utf8.elementsEqual(replacement.utf8))
            let result = try #require(session.lastNativeResult)
            guard case let .returned(.applied(_, commit, .unconfirmed(reason)), .current) = result.disposition else {
                Issue.record("The real staging outcome was lost or presented as durable")
                return
            }
            #expect(commit.operationID == mutation.operationID)
            #expect(commit.nativeCommit == owner.commitBytes)
            #expect(reason == "synthetic-owner-staging-only")
            #expect(!session.hasPendingChanges)

            // A clean second drain must not replay the native effect.
            try await session.commitPendingChanges()
            #expect(owner.mutations.count == previousCount + 1)
        }
        #expect(Set(owner.mutations.map(\.operationID)).count == replacements.count)
    }

    @Test func failedNativeSynchronizationRetainsTheLocalDraftAndStopsEntry() async throws {
        let owner = try Owner(draft: "A: admitted native text")
        let context = try HanlinMiniAppInstanceContext(access: owner)
        let session = try NativeAppTextStudioInstanceSession(instance: context, snapshot: owner.snapshot)
        let view = try makeEnteredView(session)
        defer {
            session.revoke()
            view.delegate = nil
        }
        let epoch = try #require(session.store.instanceInputEpoch)
        let replacement = "B: the selected local edit"

        #expect(!session.store.performInputAction(expected: epoch) {
            session.store.draft = replacement
            // Exercise the actual native-text identity guard after the original
            // finish boundary, before reconciliation; no substitute endpoint.
            setNativeText(view, "C: unexpected native reentry")
        })
        #expect(session.store.draft == replacement)
        #expect(!session.store.acceptsInput)
        #expect(session.hasPendingChanges)
        #expect(session.lastNativeResult == nil)
        do {
            try await session.commitPendingChanges()
            Issue.record("A failed input synchronization entered the native writer")
        } catch NativeAppTextStudioInstanceError.recoveryRequired {
            // The selected edit is retained for owner recovery, never overwritten.
        }
        #expect(owner.mutations.isEmpty)
        setNativeText(view, "D: a late native callback")
        #if canImport(UIKit)
        view.textViewDidChange(view)
        #else
        view.textDidChange(Notification(name: NSText.didChangeNotification, object: view))
        #endif
        #expect(session.store.draft == replacement)
        #expect(!session.store.performInputAction(expected: epoch) {
            session.store.draft = "must not enter"
        })
        #expect(session.store.draft == replacement)
        #expect(owner.mutations.isEmpty)
    }

    @Test func nativeSummaryLimitsDoNotRewriteTheOpaqueDraft() async throws {
        let hugeCluster = "e" + String(repeating: "\u{301}", count: 3_000)
        let boundedCluster = "e" + String(repeating: "\u{301}", count: 1_023)
        let ordinary = String(repeating: "x", count: 205)
        let cases: [(draft: String, summary: String)] = [
            (ordinary, String(repeating: "x", count: 200)),
            ("A\u{0}B\u{7}\tC\nD", "AB\tC\nD"),
            ("prefix " + hugeCluster + "tail", "prefix "),
            (hugeCluster + "tail", ""),
            (boundedCluster + boundedCluster + "123", boundedCluster + boundedCluster + "12")
        ]
        for item in cases {
            let owner = try Owner(draft: "before")
            let context = try HanlinMiniAppInstanceContext(access: owner)
            let session = try NativeAppTextStudioInstanceSession(instance: context, snapshot: owner.snapshot)
            defer { session.revoke() }
            let epoch = try #require(session.store.instanceInputEpoch)
            owner.nextPayload = try NativeAppTextStudioInstancePayload.initialState(draft: item.draft)

            // This case tests the real app mutation/summary boundary with its
            // never-entered input frontier; it does not claim native UI input.
            #expect(session.store.performInputAction(expected: epoch) {
                session.store.draft = item.draft
            })
            try await session.commitPendingChanges()
            #expect(owner.mutations.count == 1)
            let mutation = try #require(owner.mutations.first)
            #expect(mutation.fallbackSummary.utf8.elementsEqual(item.summary.utf8))
            #expect(mutation.replacementPayload == owner.nextPayload)
            #expect(session.store.draft.utf8.elementsEqual(item.draft.utf8))
            #expect(session.snapshot.payload == owner.nextPayload)
            let result = try #require(session.lastNativeResult)
            guard case let .returned(.applied(_, commit, .unconfirmed(reason)), .current) = result.disposition else {
                Issue.record("Summary formatting changed the supplied native staging outcome")
                return
            }
            #expect(commit.operationID == mutation.operationID)
            #expect(commit.nativeCommit == owner.commitBytes)
            #expect(reason == "synthetic-owner-staging-only")
        }
    }

    private func makeEnteredView(
        _ session: NativeAppTextStudioInstanceSession
    ) throws -> NativeAppTextStudioInstanceTextView {
        #if canImport(UIKit)
        let view = NativeAppTextStudioInstanceTextView()
        #else
        let view = NativeAppTextStudioInstanceTextView(frame: .zero)
        #endif
        view.store = session.store
        view.expectedInputEpoch = session.store.instanceInputEpoch
        view.frontier = session.input
        view.delegate = view
        try session.input.attach(view)
        return view
    }

    private func nativeText(_ view: NativeAppTextStudioInstanceTextView) -> String {
        #if canImport(UIKit)
        view.text ?? ""
        #else
        view.string
        #endif
    }

    private func setNativeText(_ view: NativeAppTextStudioInstanceTextView, _ text: String) {
        #if canImport(UIKit)
        view.text = text
        #else
        view.string = text
        #endif
    }

    @MainActor
    private final class Owner: HanlinMiniAppInstanceAccess {
        let identity: HanlinMiniAppInstanceIdentity
        var snapshot: HanlinMiniAppInstanceSnapshot
        var nextPayload: Data
        let commitBytes = Data("opaque-original-owner-commit-fixture".utf8)
        var mutations: [HanlinMiniAppInstanceMutation] = []

        init(draft: String) throws {
            let nativeIdentity = HanlinMiniAppInstanceIdentity(
                documentID: UUID(), instanceID: UUID(),
                appID: try HanlinAppID(validating: "nativeapp.textstudio"))
            let payload = try NativeAppTextStudioInstancePayload.initialState(draft: draft)
            identity = nativeIdentity
            snapshot = .init(identity: nativeIdentity,
                             nativeReference: Data("owner-reference-0".utf8), payload: payload)
            nextPayload = payload
        }

        func requireCurrent() throws {}

        func readState() async throws -> HanlinMiniAppInstanceSnapshot { snapshot }

        func requireSnapshot(_ candidate: HanlinMiniAppInstanceSnapshot) throws {
            guard candidate.identity == identity,
                  candidate.nativeReference == snapshot.nativeReference,
                  candidate.payload == snapshot.payload else {
                throw HanlinMiniAppInstanceError.foreignInstance
            }
        }

        func compareAndSwapState(_ mutation: HanlinMiniAppInstanceMutation) async
            -> HanlinMiniAppInstanceNativeOutcome {
            mutations.append(mutation)
            // The test supplies the next payload. This is an observed boundary,
            // not a copied native CAS algorithm or durable state implementation.
            let applied = HanlinMiniAppInstanceSnapshot(
                identity: identity,
                nativeReference: Data("owner-reference-\(mutations.count)".utf8),
                payload: nextPayload)
            let commit = HanlinMiniAppInstanceCommit(identity: identity,
                operationID: mutation.operationID, nativeCommit: commitBytes)
            snapshot = applied
            return .applied(snapshot: applied, commit: commit,
                            durability: .unconfirmed(nativeReason: "synthetic-owner-staging-only"))
        }

        func exportInstance() async throws -> Data {
            throw HanlinMiniAppInstanceError.unsupportedRuntime
        }
    }
}
#endif
