import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing
#if canImport(SwiftUI)
import SwiftUI
#endif

/// Tests the actual producer facade and lifecycle forwarding. The owner is a
/// recording boundary that returns supplied native outcomes; it implements no
/// second CAS algorithm, document store, renderer or native persistence policy.
@MainActor
@Suite("Native document MiniApp instance port")
struct HanlinMiniAppInstancePortTests {
    @Test func forwardsExactNativeReferencePayloadAndOperationID() async throws {
        let owner = try Owner()
        let context = try HanlinMiniAppInstanceContext(access: owner)
        let read = try await context.readState()
        try context.requireSnapshot(read)
        #expect(read.nativeReference == owner.snapshot.nativeReference)
        #expect(read.payload == owner.snapshot.payload)
        #expect(owner.validatedReferences == [owner.snapshot.nativeReference])
        let mutation = owner.mutation()
        let result = await context.compareAndSwapState(mutation)
        let forwarded = try #require(owner.mutations.first)
        #expect(owner.mutations.count == 1)
        #expect(forwarded.expected.identity == mutation.expected.identity)
        #expect(forwarded.expected.nativeReference == mutation.expected.nativeReference)
        #expect(forwarded.expected.payload == mutation.expected.payload)
        #expect(forwarded.replacementPayload == mutation.replacementPayload)
        #expect(forwarded.fallbackSummary == mutation.fallbackSummary)
        #expect(forwarded.operationID == mutation.operationID)
        #expect(result.identity == owner.identity && result.operationID == mutation.operationID)
        guard case let .returned(.applied(snapshot, commit, .unconfirmed(reason)), .current) = result.disposition else {
            Issue.record("The native draft result or its durability qualification was replaced"); return
        }
        #expect(snapshot.payload == owner.appliedSnapshot.payload)
        #expect(commit.nativeCommit == owner.commit.nativeCommit)
        #expect(commit.operationID == mutation.operationID && reason == "notDurable")
        #expect(try await context.exportInstance() == owner.exportBytes)
    }

    @Test func appliedNativeCommitSurvivesSourceRetirement() async throws {
        let owner = try Owner()
        let context = try HanlinMiniAppInstanceContext(access: owner)
        owner.beforeReturn = { [weak owner] in owner?.current = false }
        let result = await context.compareAndSwapState(owner.mutation())
        #expect(owner.mutations.count == 1)
        #expect(result.operationID == owner.operationID)
        guard case let .returned(.applied(_, commit, .unconfirmed(reason)), .sourceRetired) = result.disposition else {
            Issue.record("Retirement erased a returned native effect or claimed durability"); return
        }
        #expect(commit.nativeCommit == owner.commit.nativeCommit && reason == "notDurable")
        #expect(throws: HanlinMiniAppInstanceError.closed) { try context.requireCurrent() }
        let later = await context.compareAndSwapState(owner.mutation())
        guard case .notEntered = later.disposition else {
            Issue.record("A retired context entered the native writer again"); return
        }
        #expect(owner.mutations.count == 1)
    }

    @Test func appliedNativeCommitSurvivesLateTaskCancellation() async throws {
        let owner = try Owner()
        let context = try HanlinMiniAppInstanceContext(access: owner)
        // Cancel this actual operation task only after the native boundary has
        // recorded entry. No timeout, sleep loop or substitute task controller.
        owner.beforeReturn = { withUnsafeCurrentTask { $0?.cancel() } }
        let operation = Task { @MainActor in
            await context.compareAndSwapState(owner.mutation())
        }
        let result = await operation.value
        #expect(owner.mutations.count == 1 && result.operationID == owner.operationID)
        guard case let .returned(.applied(_, commit, .unconfirmed(reason)), .requestCancelled) = result.disposition else {
            Issue.record("Late cancellation lost the actual native commit"); return
        }
        #expect(commit.nativeCommit == owner.commit.nativeCommit && reason == "notDurable")
    }

    @Test func expiredIssuedAccessNeverBecomesStandaloneOrALookalike() async throws {
        var owner: Owner? = try Owner()
        weak var original = owner
        let mutation = try #require(owner).mutation()
        let context = try HanlinMiniAppInstanceContext(access: #require(owner))
        owner = nil
        #expect(original == nil, "The runtime must not retain its native note owner")
        let lookalike = try Owner()
        #expect(lookalike.identity == context.identity)
        #expect(throws: HanlinMiniAppInstanceError.closed) { try context.requireCurrent() }
        let result = await context.compareAndSwapState(mutation)
        guard case .notEntered = result.disposition else {
            Issue.record("Expired issued access was rebound or treated as standalone"); return
        }
        #expect(result.identity == context.identity && result.operationID == mutation.operationID)
        #expect(lookalike.mutations.isEmpty)
    }

    @Test func inconsistentOwnerReceiptIsPreservedWithoutBeingQualified() async throws {
        let owner = try Owner()
        let context = try HanlinMiniAppInstanceContext(access: owner)
        let foreign = HanlinMiniAppInstanceCommit(identity: owner.identity,
            operationID: UUID(), nativeCommit: Data("unexpected-original-receipt".utf8))
        owner.outcome = .applied(snapshot: owner.appliedSnapshot, commit: foreign,
                                 durability: .unconfirmed(nativeReason: "native-recovery"))
        let result = await context.compareAndSwapState(owner.mutation())
        guard case let .returned(.applied(_, actual, _), .inconsistentNativeReceipt) = result.disposition else {
            Issue.record("An inconsistent native receipt was discarded or accepted as current"); return
        }
        #expect(actual.operationID == foreign.operationID)
        #expect(actual.nativeCommit == foreign.nativeCommit)
        #expect(result.operationID == owner.operationID)
    }

    #if canImport(SwiftUI)
    @Test func mountedHandleUsesActualPresentationCallbacksAndRevokesBeforeRelease() async throws {
        let owner = try Owner()
        let context = try HanlinMiniAppInstanceContext(access: owner)
        var events: [String] = []
        var pending = true
        var revocations = 0
        var releases = 0
        let presentation = HanlinMiniAppInstancePresentation(
            view: AnyView(EmptyView()),
            commitPendingChanges: { events.append("drain"); pending = false },
            replaceSnapshot: { snapshot in
                #expect(snapshot.nativeReference == owner.snapshot.nativeReference)
                #expect(snapshot.payload == owner.snapshot.payload)
                events.append("replace")
            },
            revoke: {
                #expect(throws: HanlinMiniAppInstanceError.closed) { try context.requireCurrent() }
                revocations += 1; events.append("revoke")
            },
            hasPendingChanges: { pending }
        )
        let mounted = HanlinMiniAppMountedInstance(instance: context, presentation: presentation) {
            releases += 1; events.append("release")
        }
        #expect(mounted.identity == owner.identity && mounted.hasPendingChanges)
        try await mounted.commitPendingChanges()
        #expect(!mounted.hasPendingChanges)
        try mounted.replaceSnapshot(owner.snapshot)
        #expect(owner.validatedReferences == [owner.snapshot.nativeReference])
        mounted.revoke()
        mounted.revoke()
        #expect(events == ["drain", "replace", "revoke", "release"])
        #expect(revocations == 1 && releases == 1)
        await #expect(throws: HanlinMiniAppInstanceError.closed) {
            try await mounted.commitPendingChanges()
        }
        #expect(throws: HanlinMiniAppInstanceError.closed) {
            try mounted.replaceSnapshot(owner.snapshot)
        }
        #expect(events == ["drain", "replace", "revoke", "release"])
    }
    #endif

    @MainActor
    private final class Owner: HanlinMiniAppInstanceAccess {
        let identity: HanlinMiniAppInstanceIdentity
        let operationID: UUID
        let snapshot: HanlinMiniAppInstanceSnapshot
        let appliedSnapshot: HanlinMiniAppInstanceSnapshot
        let commit: HanlinMiniAppInstanceCommit
        let exportBytes = Data([0, 0xff, 0x7b, 0x7d])
        var mutations: [HanlinMiniAppInstanceMutation] = []
        var validatedReferences: [Data] = []
        var beforeReturn: () -> Void = {}
        var outcome: HanlinMiniAppInstanceNativeOutcome
        var current = true

        init() throws {
            let nativeIdentity = HanlinMiniAppInstanceIdentity(
                documentID: UUID(uuidString: "10000000-0000-4000-8000-000000000001")!,
                instanceID: UUID(uuidString: "10000000-0000-4000-8000-000000000002")!,
                appID: try HanlinAppID(validating: "instance.fixture"))
            // Opaque byte markers exercise transport, not a copied Notebook codec.
            let initial = HanlinMiniAppInstanceSnapshot(identity: nativeIdentity,
                nativeReference: Data("native-reference:\u{00e9}:revision-and-digest:unknown-metadata".utf8),
                payload: Data(#"{"unknown":{"array":[2,1],"text":"שלום"},"assets":["durable-object-marker"]}"#.utf8))
            let applied = HanlinMiniAppInstanceSnapshot(identity: nativeIdentity,
                nativeReference: Data("actual-native-next-reference".utf8),
                payload: Data(#"{"unknown":{"array":[2,1],"text":"חדש"},"assets":["durable-object-marker"]}"#.utf8))
            let operation = UUID(uuidString: "10000000-0000-4000-8000-000000000003")!
            let nativeCommit = HanlinMiniAppInstanceCommit(identity: nativeIdentity, operationID: operation,
                nativeCommit: Data("actual-native-commit-marker:\u{00e9}".utf8))
            identity = nativeIdentity
            operationID = operation
            snapshot = initial
            appliedSnapshot = applied
            commit = nativeCommit
            outcome = .applied(snapshot: applied, commit: nativeCommit,
                               durability: .unconfirmed(nativeReason: "notDurable"))
        }

        func requireCurrent() throws {
            guard current else { throw HanlinMiniAppInstanceError.closed }
        }

        func readState() async throws -> HanlinMiniAppInstanceSnapshot {
            try requireCurrent()
            return snapshot
        }

        func requireSnapshot(_ snapshot: HanlinMiniAppInstanceSnapshot) throws {
            try requireCurrent()
            guard snapshot.identity == identity,
                  snapshot.nativeReference == self.snapshot.nativeReference else {
                throw HanlinMiniAppInstanceError.foreignInstance
            }
            validatedReferences.append(snapshot.nativeReference)
        }

        func compareAndSwapState(_ mutation: HanlinMiniAppInstanceMutation) async
            -> HanlinMiniAppInstanceNativeOutcome {
            mutations.append(mutation)
            beforeReturn()
            return outcome
        }

        func exportInstance() async throws -> Data {
            try requireCurrent()
            return exportBytes
        }

        func mutation() -> HanlinMiniAppInstanceMutation {
            .init(expected: snapshot, replacementPayload: appliedSnapshot.payload,
                  fallbackSummary: "native summary \u{00e9}", operationID: operationID)
        }
    }
}
