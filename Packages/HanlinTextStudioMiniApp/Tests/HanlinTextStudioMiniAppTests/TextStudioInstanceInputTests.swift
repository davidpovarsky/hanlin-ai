import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing
@testable import HanlinTextStudioMiniApp
#if canImport(SwiftUI) && canImport(Combine) && (canImport(UIKit) || canImport(AppKit))
#if canImport(UIKit)
import UIKit
import SwiftUI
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

    #if canImport(UIKit)
    @Test func mountedUIKitEditorScalesWithoutChangingTextOrSelection() async throws {
        let draft = "A real editor: שלום e\u{301} 👩🏽‍💻\nSelection survives font changes."
        let owner = try Owner(draft: draft)
        let context = try HanlinMiniAppInstanceContext(access: owner)
        let session = try NativeAppTextStudioInstanceSession(instance: context, snapshot: owner.snapshot)
        defer { session.revoke() }
        let epoch = try #require(session.store.instanceInputEpoch)

        // Mount the original root and its private representable in an owned
        // UIKit hierarchy. The editor has no foreground-scene prerequisite;
        // this component case does not create an app lifecycle or keyboard host.
        let container = UIViewController()
        container.loadViewIfNeeded()
        container.view.frame = CGRect(x: 0, y: 0, width: 600, height: 800)
        container.traitOverrides.preferredContentSizeCategory = .large
        let host = UIHostingController(rootView: NativeAppTextStudioRootView(instanceSession: session))
        container.addChild(host)
        host.view.frame = container.view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.view.addSubview(host.view)
        host.didMove(toParent: container)
        let window = UIWindow(frame: container.view.bounds)
        window.rootViewController = container
        defer {
            session.revoke()
            window.isHidden = true
            window.rootViewController = nil
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        window.isHidden = false

        func originalEditor(in root: UIView) -> NativeAppTextStudioInstanceTextView? {
            if let editor = root as? NativeAppTextStudioInstanceTextView { return editor }
            for child in root.subviews {
                if let editor = originalEditor(in: child) { return editor }
            }
            return nil
        }

        // Wait only for actual UIKit/SwiftUI work. No font is assigned by the
        // test, no endpoint is manufactured, and no render callback is invoked.
        func settleUntil(_ phase: String, _ condition: () -> Bool) async throws {
            for _ in 0..<300 {
                try Task.checkCancellation()
                container.updateTraitsIfNeeded()
                container.view.setNeedsLayout()
                container.view.layoutIfNeeded()
                host.view.setNeedsLayout()
                host.view.layoutIfNeeded()
                if condition() { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            let observed = originalEditor(in: host.view)
            let editorCategory = observed?.traitCollection.preferredContentSizeCategory.rawValue ?? "absent"
            let fontPointSize = observed?.font?.pointSize.description ?? "absent"
            let state = """
                phase=\(phase); containerCategory=\(container.traitCollection.preferredContentSizeCategory.rawValue); \
                hostCategory=\(host.traitCollection.preferredContentSizeCategory.rawValue); \
                editorCategory=\(editorCategory); fontPointSize=\(fontPointSize); \
                editorFound=\(observed != nil); editorInHierarchy=\(observed?.isDescendant(of: host.view) ?? false); \
                containerWindow=\(container.view.window != nil); hostWindow=\(host.view.window != nil); \
                editorWindow=\(observed?.window != nil)
                """
            try #require(condition(),
                "The mounted original editor did not reach its requested trait/font state. \(state)")
        }

        try await settleUntil("mount original editor") { originalEditor(in: host.view) != nil }
        let editor = try #require(originalEditor(in: host.view))
        try await settleUntil("initial large category and positive font") {
            editor.traitCollection.preferredContentSizeCategory == .large
                && (editor.font?.pointSize ?? 0) > 0
        }
        #expect(window.rootViewController === container)
        #expect(container.view.window === window)
        #expect(host.view.window === window)
        #expect(editor.window === window)
        #expect(host.parent === container)
        #expect(host.view.superview === container.view)
        #expect(editor.isDescendant(of: host.view))
        #expect(editor.store === session.store)
        #expect(editor.frontier === session.input)
        #expect(editor.expectedInputEpoch == epoch)
        #expect(editor.isEditable)
        #expect(editor.isSelectable)
        #expect(editor.adjustsFontForContentSizeCategory)
        #expect(editor.font?.fontDescriptor.symbolicTraits.contains(.traitMonoSpace) == true)
        #expect((editor.text ?? "").utf8.elementsEqual(draft.utf8))
        #expect(session.store.draft.utf8.elementsEqual(draft.utf8))
        let baseline = try #require(editor.font?.pointSize)
        let selection = (draft as NSString).range(of: "שלום")
        try #require(selection.location != NSNotFound)
        editor.selectedRange = selection
        try #require(editor.selectedRange == selection)

        for category in [UIContentSizeCategory.accessibilityExtraExtraExtraLarge, .small, .large] {
            container.traitOverrides.preferredContentSizeCategory = category
            try await settleUntil("category \(category.rawValue), baseline \(baseline)") {
                guard editor.traitCollection.preferredContentSizeCategory == category,
                      let size = editor.font?.pointSize else { return false }
                if category == .accessibilityExtraExtraExtraLarge { return size > baseline }
                if category == .small { return size < baseline }
                return abs(size - baseline) < 0.001
            }
            // It must be the same admitted endpoint; recreating a text view
            // would conceal lost selection or a missing automatic update.
            #expect(originalEditor(in: host.view) === editor)
            #expect(editor.isDescendant(of: host.view))
            #expect(editor.store === session.store)
            #expect(editor.frontier === session.input)
            #expect(editor.expectedInputEpoch == epoch)
            #expect(editor.isEditable)
            #expect(editor.isSelectable)
            #expect(editor.selectedRange == selection)
            #expect((editor.text ?? "").utf8.elementsEqual(draft.utf8))
            #expect(session.store.draft.utf8.elementsEqual(draft.utf8))
            #expect(session.snapshot.identity == owner.snapshot.identity)
            #expect(session.snapshot.nativeReference == owner.snapshot.nativeReference)
            #expect(session.snapshot.payload == owner.snapshot.payload)
            #expect(session.lastNativeResult == nil)
            #expect(owner.mutations.isEmpty)
        }
    }
    #endif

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
