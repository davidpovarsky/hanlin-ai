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

