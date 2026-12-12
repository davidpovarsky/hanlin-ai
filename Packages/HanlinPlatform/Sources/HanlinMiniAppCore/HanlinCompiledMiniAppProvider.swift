import Foundation
import HanlinPlatformContracts
#if canImport(SwiftUI)
import SwiftUI
#endif

public enum NativePresentationMode: String, Codable, Hashable, Sendable {
    case fullApp
    case chatCard
    case compact
}

/// These IDs come from the native document. The app remains its canonical principal.
/// A native document UUID is not a UnifiedDocuments logicalID or a filesystem path.
public struct HanlinMiniAppInstanceIdentity: Equatable, Hashable, Sendable {
    public let documentID: UUID
    public let instanceID: UUID
    public let appID: HanlinAppID

    public init(documentID: UUID, instanceID: UUID, appID: HanlinAppID) {
        self.documentID = documentID
        self.instanceID = instanceID
        self.appID = appID
    }
}

/// A current native draft snapshot. Reading it makes no claim about disk durability.
/// nativeReference carries the complete owner-encoded reference, including its
/// revision, digest and metadata. The host must not reduce it to a numeric revision.
/// payload is kept byte-for-byte; the native owner admits its actual format and assets.
public struct HanlinMiniAppInstanceSnapshot: Sendable {
    public let identity: HanlinMiniAppInstanceIdentity
    public let nativeReference: Data
    public let payload: Data

    public init(identity: HanlinMiniAppInstanceIdentity, nativeReference: Data, payload: Data) {
        self.identity = identity
        self.nativeReference = nativeReference
        self.payload = payload
    }
}

/// One original native CAS operation. Reusing operationID is safe only under the
/// owner's exact current-operation replay rules; this is not an unbounded replay log.
public struct HanlinMiniAppInstanceMutation: Sendable {
    public let expected: HanlinMiniAppInstanceSnapshot
    public let replacementPayload: Data
    public let fallbackSummary: String
    public let operationID: UUID

    public init(expected: HanlinMiniAppInstanceSnapshot, replacementPayload: Data,
                fallbackSummary: String, operationID: UUID) {
        self.expected = expected
        self.replacementPayload = replacementPayload
        self.fallbackSummary = fallbackSummary
        self.operationID = operationID
    }
}

/// The actual native commit, not a producer-generated receipt or a disk ACK.
/// nativeCommit is the owner's exact encoding of its original commit type.
public struct HanlinMiniAppInstanceCommit: Sendable {
    public let identity: HanlinMiniAppInstanceIdentity
    public let operationID: UUID
    public let nativeCommit: Data

    public init(identity: HanlinMiniAppInstanceIdentity, operationID: UUID, nativeCommit: Data) {
        self.identity = identity
        self.operationID = operationID
        self.nativeCommit = nativeCommit
    }
}

public enum HanlinMiniAppInstanceDurability: Sendable {
    /// Only the original native persistence/receipt check may issue this value.
    case confirmed
    /// A staged draft or a held/failed/uncertain native save is not a rollback.
    /// The native owner retains its recovery flow; the producer must not replay blindly.
    case unconfirmed(nativeReason: String)
}

/// The native writer must preserve this outcome even if its later flush fails.
/// An applied outcome also covers an exact current-operation replay that returns
/// the original commit; it does not assert that another side effect was performed.
public enum HanlinMiniAppInstanceNativeOutcome: Sendable {
    case notApplied(nativeReason: String)
    case applied(snapshot: HanlinMiniAppInstanceSnapshot, commit: HanlinMiniAppInstanceCommit,
                 durability: HanlinMiniAppInstanceDurability)
    case unresolved(lastKnownCommit: HanlinMiniAppInstanceCommit?, nativeReason: String)
}

public enum HanlinMiniAppInstanceDelivery: Sendable {
    case current
    case sourceRetired
    case requestCancelled
    case inconsistentNativeReceipt
}

/// A post-write lifetime or cancellation check never discards a returned native
/// outcome. Consumers must resolve uncertain effects through the original owner.
public struct HanlinMiniAppInstanceMutationResult: Sendable {
    public enum Disposition: Sendable {
        case notEntered
        case returned(HanlinMiniAppInstanceNativeOutcome, delivery: HanlinMiniAppInstanceDelivery)
    }

    public let identity: HanlinMiniAppInstanceIdentity
    public let operationID: UUID
    public let disposition: Disposition

    public init(identity: HanlinMiniAppInstanceIdentity, operationID: UUID, disposition: Disposition) {
        self.identity = identity
        self.operationID = operationID
        self.disposition = disposition
    }
}

/// Issued by the actual mounted document/consent owner for one exact instance.
/// A conforming object is not proof of authority by itself: requireCurrent and
/// every native writer must enforce the original permission, lifetime and CAS gates.
@MainActor
public protocol HanlinMiniAppInstanceAccess: AnyObject {
    var identity: HanlinMiniAppInstanceIdentity { get }

    func requireCurrent() throws
    func readState() async throws -> HanlinMiniAppInstanceSnapshot
    /// Validate this exact full reference against the current native editor before
    /// mounting or applying an authoritative replacement. CAS replay remains in the writer.
    func requireSnapshot(_ snapshot: HanlinMiniAppInstanceSnapshot) throws

    /// Native implementation must use its original reference/operationID/commit,
    /// preserve native logicalID/projection/unknown fields, and return the effect
    /// plus durability/recovery outcome. Do not throw away an applied commit when
    /// flush fails. Do not recursively flush from an input frontier being drained
    /// by the native editor: that path stages the native draft and reports unconfirmed.
    func compareAndSwapState(_ mutation: HanlinMiniAppInstanceMutation) async
        -> HanlinMiniAppInstanceNativeOutcome

    /// The owner supplies its original export representation and actual asset
    /// retention guarantees. This port defines no independent asset transaction.
    func exportInstance() async throws -> Data
}

public enum HanlinMiniAppInstanceError: Error, Equatable {
    case closed
    case foreignInstance
    case unsupportedRuntime
}

/// Captures the exact issued access before suspension. Expiration never becomes
/// the standalone app path, and a mounted runtime does not keep its note alive.
@MainActor
public final class HanlinMiniAppInstanceContext {
    public let identity: HanlinMiniAppInstanceIdentity
    private weak var access: (any HanlinMiniAppInstanceAccess)?
    private var retired = false

    public init(access: any HanlinMiniAppInstanceAccess) throws {
        identity = access.identity
        self.access = access
        try requireCurrent()
    }

    public func requireCurrent() throws {
        try Task.checkCancellation()
        guard !retired, let access else { throw HanlinMiniAppInstanceError.closed }
        guard access.identity == identity else { throw HanlinMiniAppInstanceError.foreignInstance }
        try access.requireCurrent()
        guard !retired, access.identity == identity else { throw HanlinMiniAppInstanceError.closed }
    }

    public func requireSnapshot(_ snapshot: HanlinMiniAppInstanceSnapshot) throws {
        try requireCurrent()
        guard snapshot.identity == identity else { throw HanlinMiniAppInstanceError.foreignInstance }
        guard let access else { throw HanlinMiniAppInstanceError.closed }
        try access.requireSnapshot(snapshot)
        try requireCurrent()
    }

    public func readState() async throws -> HanlinMiniAppInstanceSnapshot {
        try requireCurrent()
        guard let access else { throw HanlinMiniAppInstanceError.closed }
        let snapshot = try await access.readState()
        try requireCurrent()
        guard snapshot.identity == identity else { throw HanlinMiniAppInstanceError.foreignInstance }
        return snapshot
    }

    public func compareAndSwapState(_ mutation: HanlinMiniAppInstanceMutation) async
        -> HanlinMiniAppInstanceMutationResult {
        func result(_ disposition: HanlinMiniAppInstanceMutationResult.Disposition)
            -> HanlinMiniAppInstanceMutationResult {
            .init(identity: identity, operationID: mutation.operationID, disposition: disposition)
        }
        do { try requireCurrent() } catch { return result(.notEntered) }
        guard mutation.expected.identity == identity, let access else { return result(.notEntered) }
        let outcome = await access.compareAndSwapState(mutation)

        // Native application may have happened before cancellation or retirement.
        // Preserve that exact outcome; do not convert the post-check into a throw.
        let receiptMatches: Bool
        switch outcome {
        case .notApplied:
            receiptMatches = true
        case let .applied(snapshot, commit, _):
            receiptMatches = snapshot.identity == identity && commit.identity == identity
                && commit.operationID == mutation.operationID
        case let .unresolved(commit, _):
            receiptMatches = commit.map {
                $0.identity == identity && $0.operationID == mutation.operationID
            } ?? true
        }
        if !receiptMatches { return result(.returned(outcome, delivery: .inconsistentNativeReceipt)) }
        if Task.isCancelled { return result(.returned(outcome, delivery: .requestCancelled)) }
        do { try requireCurrent() }
        catch { return result(.returned(outcome, delivery: .sourceRetired)) }
        return result(.returned(outcome, delivery: .current))
    }

    public func exportInstance() async throws -> Data {
        try requireCurrent()
        guard let access else { throw HanlinMiniAppInstanceError.closed }
        let result = try await access.exportInstance()
        try requireCurrent()
        return result
    }

    /// Retires only this runtime's access. It does not delete, roll back, flush or
    /// claim persistence of the native document or any of its retained assets.
    public func invalidate() { retired = true }
}

public struct HanlinMiniAppHostContext: Sendable {
    public let appID: HanlinAppID
    public let storage: HanlinMiniAppStorageContext
    public let requestBroker: HanlinMiniAppRequestBroker
    public let network: @Sendable (URL) async throws -> String
    public let dismiss: @MainActor @Sendable () -> Void
    public let requestWidgetRefresh: (@MainActor @Sendable () -> Void)?
    /// Input and return route for this foreground invocation, independent per scene.
    public let sharedInput: HanlinValue?
    public let completeSharedRequest: (@MainActor @Sendable (HanlinValue) async throws -> Void)?

    public init(
        appID: HanlinAppID,
        storage: HanlinMiniAppStorageContext,
        requestBroker: HanlinMiniAppRequestBroker,
        network: @escaping @Sendable (URL) async throws -> String,
        dismiss: @escaping @MainActor @Sendable () -> Void = {},
        requestWidgetRefresh: (@MainActor @Sendable () -> Void)? = nil,
        sharedInput: HanlinValue? = nil,
        completeSharedRequest: (@MainActor @Sendable (HanlinValue) async throws -> Void)? = nil
    ) {
        self.appID = appID
        self.storage = storage
        self.requestBroker = requestBroker
        self.network = network
        self.dismiss = dismiss
        self.requestWidgetRefresh = requestWidgetRefresh
        self.sharedInput = sharedInput
        self.completeSharedRequest = completeSharedRequest
    }
}

public protocol HanlinCompiledMiniAppProvider: Sendable {
    var registration: any HanlinStaticMiniAppRegistration { get }
    var descriptor: HanlinAppDescriptor { get }
    var appID: HanlinAppID { get }
    #if canImport(SwiftUI)
    @MainActor
    func makeRootView(context: HanlinMiniAppHostContext) -> AnyView
    #endif
}

#if canImport(SwiftUI)
/// Original app-owned view and state lifecycle. Implementations must use their real
/// input frontier and authoritative snapshot replacement, not no-op acknowledgments.
/// Returning from commitPendingChanges stages input; only the native document flush
/// can establish durability. Revocation never implies a save or native rollback.
@MainActor
public final class HanlinMiniAppInstancePresentation {
    public let view: AnyView
    public let commitPendingChanges: @MainActor () async throws -> Void
    public let replaceSnapshot: @MainActor (HanlinMiniAppInstanceSnapshot) throws -> Void
    public let revoke: @MainActor () -> Void
    public let hasPendingChanges: @MainActor () -> Bool

    public init(
        view: AnyView,
        commitPendingChanges: @escaping @MainActor () async throws -> Void,
        replaceSnapshot: @escaping @MainActor (HanlinMiniAppInstanceSnapshot) throws -> Void,
        revoke: @escaping @MainActor () -> Void,
        hasPendingChanges: @escaping @MainActor () -> Bool
    ) {
        self.view = view
        self.commitPendingChanges = commitPendingChanges
        self.replaceSnapshot = replaceSnapshot
        self.revoke = revoke
        self.hasPendingChanges = hasPendingChanges
    }
}

/// One original app presentation owned by a native document. Keep this handle
/// across inline/fullscreen transitions; disappearing UI is not an instruction to
/// create a second runtime or to save/discard the native draft.
@MainActor
public final class HanlinMiniAppMountedInstance {
    public let identity: HanlinMiniAppInstanceIdentity
    public var view: AnyView { presentation.view }
    public var hasPendingChanges: Bool { !retired && presentation.hasPendingChanges() }

    private let instance: HanlinMiniAppInstanceContext
    private let presentation: HanlinMiniAppInstancePresentation
    private let releaseRuntime: @MainActor () -> Void
    private var retired = false

    public init(instance: HanlinMiniAppInstanceContext,
                presentation: HanlinMiniAppInstancePresentation,
                releaseRuntime: @escaping @MainActor () -> Void) {
        identity = instance.identity
        self.instance = instance
        self.presentation = presentation
        self.releaseRuntime = releaseRuntime
    }

    public func commitPendingChanges() async throws {
        try requireCurrent()
        try await presentation.commitPendingChanges()
        try requireCurrent()
    }

    /// The native owner first applies its authoritative Undo/Redo/reopen state.
    /// This replaces only the original runtime's presentation of that snapshot.
    public func replaceSnapshot(_ snapshot: HanlinMiniAppInstanceSnapshot) throws {
        try requireCurrent()
        try instance.requireSnapshot(snapshot)
        try presentation.replaceSnapshot(snapshot)
        try requireCurrent()
    }

    /// Native close must complete its original drain/flush before calling revoke.
    /// Explicit retirement/cancel may revoke without a save, but is never a disk ACK.
    public func revoke() {
        guard !retired else { return }
        retired = true
        instance.invalidate()
        presentation.revoke()
        releaseRuntime()
    }

    private func requireCurrent() throws {
        guard !retired else { throw HanlinMiniAppInstanceError.closed }
        try instance.requireCurrent()
    }

    isolated deinit { revoke() }
}

/// Explicit adoption by the original registered app. Ordinary makeRootView is not
/// an instance implementation and is never used as a fallback for this operation.
public protocol HanlinCompiledInstanceMiniAppProvider: HanlinCompiledMiniAppProvider {
    @MainActor
    func makeInstancePresentation(
        context: HanlinMiniAppHostContext,
        instance: HanlinMiniAppInstanceContext,
        snapshot: HanlinMiniAppInstanceSnapshot
    ) throws -> HanlinMiniAppInstancePresentation
}
#endif

public protocol HanlinCompiledEmbeddedResultProvider: HanlinCompiledMiniAppProvider {
    #if canImport(SwiftUI)
    @MainActor
    func makeEmbeddedView(
        handler: String,
        payload: HanlinEmbeddedResultPayload,
        context: HanlinMiniAppHostContext
    ) -> AnyView?
    #endif
}

public extension HanlinCompiledMiniAppProvider {
    var descriptor: HanlinAppDescriptor {
        guard let desc = try? registration.appDescriptor() else {
            preconditionFailure("Failed to resolve descriptor")
        }
        return desc
    }
    var appID: HanlinAppID { registration.appID }
}

public final class HanlinCompiledMiniAppRegistry: @unchecked Sendable {
    public static let shared = HanlinCompiledMiniAppRegistry()
    private var providers: [HanlinAppID: any HanlinCompiledMiniAppProvider] = [:]
    private let lock = NSLock()

    public init() {}

    public func register(_ provider: any HanlinCompiledMiniAppProvider) {
        lock.lock()
        defer { lock.unlock() }
        providers[provider.appID] = provider
    }

    public func provider(for appID: HanlinAppID) -> (any HanlinCompiledMiniAppProvider)? {
        lock.lock()
        defer { lock.unlock() }
        return providers[appID]
    }

    public func allProviders() -> [any HanlinCompiledMiniAppProvider] {
        lock.lock()
        defer { lock.unlock() }
        return Array(providers.values).sorted { $0.appID.rawValue < $1.appID.rawValue }
    }
}

public struct HanlinCompiledMiniAppDiscovery: HanlinMiniAppDiscovery, Sendable {
    private let registry: HanlinCompiledMiniAppRegistry

    public init(registry: HanlinCompiledMiniAppRegistry = .shared) {
        self.registry = registry
    }

    public func registrations() async throws -> [any HanlinMiniAppRegistration] {
        registry.allProviders().map(\.registration)
    }

    public func registration(for appID: HanlinAppID) async throws -> (any HanlinMiniAppRegistration)? {
        registry.provider(for: appID)?.registration
    }

    public func catalogSnapshot(
        revision: HanlinCatalogRevision = .init(1)
    ) async throws -> HanlinCatalogSnapshot {
        let descriptors = registry.allProviders().map(\.descriptor)
        return HanlinCatalogSnapshot(
            revision: revision,
            generatedAt: .now,
            apps: descriptors
        )
    }
}
