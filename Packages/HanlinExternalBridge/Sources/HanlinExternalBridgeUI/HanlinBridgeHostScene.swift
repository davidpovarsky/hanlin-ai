import Foundation
import HanlinExternalBridge
import Observation

/// A revoked route is not evidence that its original native effects have finished.
/// These bounded failures keep a replacement owner from being admitted.
public enum HanlinBridgeHostRetirementError: Error, Equatable, Sendable {
    case nativeDrainUnavailable
    case nativeDrainFailed
    case bridgeCleanupFailed
}

/// One original client and authority, owned by one native scene. The factory that
/// creates this value may perform an exclusive native-chat handoff first. It must
/// never clone an embedded session or widen the original host's permissions.
@MainActor
public final class HanlinBridgeHostInstallation {
    public let client: HanlinExternalBridgeClient
    let sessionProvider: HanlinExternalBridgeClient.SessionProvider
    let validateHost: @MainActor @Sendable () throws -> Void
    let invalidateExternalAuthority: @MainActor @Sendable () -> Void
    let drainExternalAuthority: (@MainActor @Sendable () async throws -> Void)?
    let authorizeConnection: (@MainActor @Sendable () async throws -> Void)?
    let requestSelectionAccess: (@MainActor @Sendable (Bool) async throws -> Void)?
    let requestWriteAccess: (@MainActor @Sendable (Bool) async throws -> Void)?
    private var claimed = false

    public init(
        client: HanlinExternalBridgeClient,
        sessionProvider: @escaping HanlinExternalBridgeClient.SessionProvider,
        validateHost: @escaping @MainActor @Sendable () throws -> Void,
        invalidateExternalAuthority: @escaping @MainActor @Sendable () -> Void,
        drainExternalAuthority: (@MainActor @Sendable () async throws -> Void)? = nil,
        authorizeConnection: (@MainActor @Sendable () async throws -> Void)? = nil,
        requestSelectionAccess: (@MainActor @Sendable (Bool) async throws -> Void)? = nil,
        requestWriteAccess: (@MainActor @Sendable (Bool) async throws -> Void)? = nil
    ) {
        self.client = client
        self.sessionProvider = sessionProvider
        self.validateHost = validateHost
        self.invalidateExternalAuthority = invalidateExternalAuthority
        self.drainExternalAuthority = drainExternalAuthority
        self.authorizeConnection = authorizeConnection
        self.requestSelectionAccess = requestSelectionAccess
        self.requestWriteAccess = requestWriteAccess
    }

    fileprivate func claim() throws {
        guard !claimed else { throw HanlinExternalBridgeError.invalidConfiguration }
        claimed = true
    }
}

/// Presentation and lifecycle glue for the ORIGINAL P3 client. It does not store
/// grants, create sessions, implement transport, or turn display scope into authority.
/// Retain above any local chat sheet that an exclusive external handoff must close.
@MainActor @Observable
public final class HanlinBridgeHostScene {
    public typealias InstallationFactory = @MainActor @Sendable () async throws -> HanlinBridgeHostInstallation

    public private(set) var snapshot: HanlinBridgeConnectionSnapshot
    public let scope: HanlinBridgeScopeDisplay
    public private(set) var lastCleanupError: HanlinExternalBridgeError?
    public var isConfigured: Bool { installation != nil && !retired }
    public var hasConnectionSetup: Bool { makeInstallation != nil && !retired }

    @ObservationIgnored private let disabledSnapshot: HanlinBridgeConnectionSnapshot
    @ObservationIgnored private let makeInstallation: InstallationFactory?
    private var installation: HanlinBridgeHostInstallation?
    @ObservationIgnored private var availability: HanlinBridgeSceneAvailability = .background
    @ObservationIgnored private var epoch = UUID()
    @ObservationIgnored private var held = true
    private var retired = false
    @ObservationIgnored private var observationRequested = false
    @ObservationIgnored private var observationID: UUID?
    @ObservationIgnored private var observationTask: Task<Void, Never>?
    @ObservationIgnored private var suspensionTask: Task<Void, Never>?
    @ObservationIgnored private var retirementTask: Task<Void, any Error>?
    @ObservationIgnored private var retirementFailure: HanlinBridgeHostRetirementError?
    @ObservationIgnored private var hostActionID: UUID?
    @ObservationIgnored private var hostAction: Task<Void, any Error>?

    public init(
        appDisplayName: String,
        deviceDisplayName: String,
        scope: HanlinBridgeScopeDisplay = .init(),
        makeInstallation: InstallationFactory? = nil
    ) {
        let disabled = HanlinBridgeConnectionSnapshot(
            appDisplayName: appDisplayName, deviceDisplayName: deviceDisplayName)
        snapshot = disabled
        disabledSnapshot = disabled
        self.scope = scope
        self.makeInstallation = makeInstallation
    }

    /// No factory means no connect/permission action. A disabled snapshot records
    /// the absence of a local connection; it is never a simulated network failure.
    public var settingsActions: HanlinBridgeSettingsActions {
        guard !retired else { return .init() }
        return .init(
            connect: makeInstallation != nil || installation != nil ? { [weak self] in
                guard let self else { throw CancellationError() }
                try await self.performHostAction { try await self.connect(authorize: true) }
            } : nil,
            disconnect: installation != nil ? { [weak self] in
                guard let self else { throw CancellationError() }
                try await self.disconnect(revokeCredentials: false)
            } : nil,
            retry: installation != nil ? { [weak self] in
                guard let self else { throw CancellationError() }
                try await self.performHostAction { try await self.connect(authorize: false) }
            } : nil,
            revoke: installation != nil ? { [weak self] in
                guard let self else { throw CancellationError() }
                try await self.disconnect(revokeCredentials: true)
            } : nil,
            requestSelectionAccess: installation?.requestSelectionAccess != nil ? { [weak self] value in
                guard let self else { throw CancellationError() }
                try await self.performHostAction { try await self.changePermission(selection: true, value: value) }
            } : nil,
            requestWriteAccess: installation?.requestWriteAccess != nil ? { [weak self] value in
                guard let self else { throw CancellationError() }
                try await self.performHostAction { try await self.changePermission(selection: false, value: value) }
            } : nil)
    }

    /// Starts one scene-owned observation. This never connects or opens OAuth UI.
    /// The original client remains the only producer of live connection snapshots.
    public func observe() async {
        guard !retired else { return }
        observationRequested = true
        startObservation()
    }

    public func setAvailability(_ value: HanlinBridgeSceneAvailability) async {
        guard !retired else { return }
        if !value.permitsLiveConnection {
            await suspend(to: value).value
            return
        }
        let ticket = beginTransition()
        availability = value
        if let suspensionTask { await suspensionTask.value }
        guard ticket == epoch, !retired, !Task.isCancelled, let installation else { return }
        if value.permitsLiveConnection {
            do { try validate(ticket, installation) }
            catch { _ = retire(); return }
        }
        await installation.client.setAvailability(value)
        await finishTransition(ticket, installation)
        startObservation()
    }

    /// The native owner changes its original context before calling this method.
    /// The provider must issue new authority; no historic session is restored here.
    public func contextChanged() async {
        guard !retired else { return }
        let ticket = beginTransition()
        guard let installation else { return }
        installation.invalidateExternalAuthority()
        guard ticket == epoch, !retired else { return }
        await installation.client.contextChanged()
        await finishTransition(ticket, installation)
    }

    /// Reversible local revocation and callback cleanup for a temporarily hidden root.
    /// Completion is NOT a native-effect drain or an exclusive-handoff barrier.
    /// Use `try await retire().value` before admitting a replacement owner.
    @discardableResult
    public func suspend() -> Task<Void, Never> {
        suspend(to: .background)
    }

    private func suspend(to value: HanlinBridgeSceneAvailability) -> Task<Void, Never> {
        if let retirementTask { return Task { _ = await retirementTask.result } }
        availability = value
        _ = beginTransition()
        let observation = stopObservation()
        let pendingAction = hostAction
        pendingAction?.cancel()
        let original = installation
        let previous = suspensionTask
        let task = Task {
            if let previous { await previous.value }
            if let pendingAction { _ = await pendingAction.result }
            if let observation { await observation.value }
            if let original { await original.client.setAvailability(value) }
        }
        suspensionTask = task
        original?.invalidateExternalAuthority()
        return task
    }

    /// Terminal for this owner. Reentrant calls return the SAME checked task.
    /// A replacement owner is allowed only after `try await retire().value` succeeds.
    /// The original client revokes the route, then the original native host must join
    /// its real workers and reconcile effect receipts. Missing/failed native drain
    /// permanently fails this task; view disappearance or cancellation is insufficient.
    @discardableResult
    public func retire() -> Task<Void, any Error> {
        if let retirementTask { return retirementTask }
        retired = true
        _ = beginTransition()
        let observation = stopObservation()
        let pendingSuspension = suspensionTask
        let pendingAction = hostAction
        pendingAction?.cancel()
        let original = installation
        let task = Task<Void, any Error> { [self] in
            if let pendingSuspension { await pendingSuspension.value }
            if let pendingAction { _ = await pendingAction.result }
            if let observation { await observation.value }
            if let original {
                await cleanupRetiredInstallation(original)
            }
            // A factory may have returned only AFTER retirement captured nil above.
            // Its rejected installation is drained in connect() before hostAction ends.
            if let retirementFailure { throw retirementFailure }
        }
        retirementTask = task
        original?.invalidateExternalAuthority()
        return task
    }

    private func connect(authorize: Bool) async throws {
        guard !retired, availability.permitsLiveConnection else { throw HanlinExternalBridgeError.offline }
        let ticket = beginTransition()
        do {
            if installation == nil {
                guard let makeInstallation else { throw HanlinExternalBridgeError.invalidConfiguration }
                let created = try await makeInstallation()
                // A rejected second owner must not disconnect the first owner's client.
                try created.claim()
                do { try validate(ticket, created) }
                catch {
                    created.invalidateExternalAuthority()
                    await cleanupRetiredInstallation(created)
                    throw error
                }
                installation = created
            }
            guard let installation else { throw HanlinExternalBridgeError.invalidConfiguration }
            try validate(ticket, installation)
            if authorize, let authorizeConnection = installation.authorizeConnection {
                try await authorizeConnection()
                try validate(ticket, installation)
            }
            if let suspensionTask { await suspensionTask.value }
            try validate(ticket, installation)
            await installation.client.setAvailability(availability)
            try validate(ticket, installation)
            await installation.client.start(sessionProvider: installation.sessionProvider)
            try validate(ticket, installation)
            await finishTransition(ticket, installation)
            try validate(ticket, installation)
            startObservation()
        } catch {
            if ticket == epoch, !retired, let installation {
                installation.invalidateExternalAuthority()
                // This failed attempt still owns the ticket. Do not clean up a successor.
                if ticket == epoch, !retired {
                    do { try await installation.client.disconnect() }
                    catch { recordCleanupError(error) }
                    await finishTransition(ticket, installation)
                }
            }
            throw error
        }
    }

    private func disconnect(revokeCredentials: Bool) async throws {
        guard !retired, let installation else { throw HanlinExternalBridgeError.invalidConfiguration }
        let ticket = beginTransition()
        let pendingAction = hostAction
        pendingAction?.cancel()
        installation.invalidateExternalAuthority()
        if let pendingAction { _ = await pendingAction.result }
        guard ticket == epoch, !retired else { throw HanlinExternalBridgeError.staleRoute }
        do { try await installation.client.disconnect(revokeCredentials: revokeCredentials) }
        catch {
            recordCleanupError(error)
            await finishTransition(ticket, installation)
            throw error
        }
        await finishTransition(ticket, installation)
    }

    private func changePermission(selection: Bool, value: Bool) async throws {
        guard !retired, let installation else { throw HanlinExternalBridgeError.invalidConfiguration }
        if value, !snapshot.hasLiveLease(at: .now) { throw HanlinExternalBridgeError.expiredLease }
        let ticket = beginTransition()
        try validate(ticket, installation)
        let action = selection ? installation.requestSelectionAccess : installation.requestWriteAccess
        guard let action else { throw HanlinExternalBridgeError.denied }
        installation.invalidateExternalAuthority()
        try validate(ticket, installation)
        await installation.client.setAvailability(.background)
        do {
            try validate(ticket, installation)
            try await action(value)
            try validate(ticket, installation)
            await installation.client.contextChanged()
            try validate(ticket, installation)
            await installation.client.setAvailability(availability)
            try validate(ticket, installation)
            await finishTransition(ticket, installation)
            try validate(ticket, installation)
        } catch {
            if ticket == epoch, !retired {
                installation.invalidateExternalAuthority()
                if ticket == epoch, !retired {
                    do { try await installation.client.disconnect() }
                    catch { recordCleanupError(error) }
                    await finishTransition(ticket, installation)
                }
            }
            throw error
        }
    }

    private func performHostAction(_ action: @escaping @MainActor @Sendable () async throws -> Void) async throws {
        guard !retired, hostAction == nil else { throw HanlinExternalBridgeError.staleRoute }
        let id = UUID()
        let task = Task { try await action() }
        hostActionID = id
        hostAction = task
        defer {
            if hostActionID == id { hostActionID = nil; hostAction = nil }
        }
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func beginTransition() -> UUID {
        epoch = UUID()
        held = true
        snapshot = disabledSnapshot
        return epoch
    }

    private func validate(_ ticket: UUID, _ original: HanlinBridgeHostInstallation) throws {
        try Task.checkCancellation()
        guard !retired, epoch == ticket, availability.permitsLiveConnection else {
            throw HanlinExternalBridgeError.staleRoute
        }
        try original.validateHost()
        // Original native callbacks may synchronously revoke or replace a source.
        guard !retired, epoch == ticket, availability.permitsLiveConnection else {
            throw HanlinExternalBridgeError.staleRoute
        }
        try Task.checkCancellation()
    }

    private func finishTransition(_ ticket: UUID, _ original: HanlinBridgeHostInstallation) async {
        let current = await original.client.currentState()
        guard !retired, epoch == ticket, installation === original else { return }
        guard availability.permitsLiveConnection else { return }
        do { try validate(ticket, original) }
        catch { _ = retire(); return }
        held = false
        snapshot = current
    }

    private func startObservation() {
        guard observationRequested, observationTask == nil, !retired, let installation else { return }
        let token = UUID()
        observationID = token
        observationTask = Task { [weak self, installation] in
            let stream = await installation.client.states()
            for await _ in stream {
                guard !Task.isCancelled, let self, self.observationID == token, !self.retired else { break }
                let ticket = self.epoch
                // Refresh rather than publishing an event buffered before native revocation.
                let current = await installation.client.currentState()
                guard !Task.isCancelled, self.observationID == token, !self.held,
                      self.epoch == ticket, self.installation === installation else { continue }
                do { try self.validate(ticket, installation) }
                catch { _ = self.retire(); break }
                self.snapshot = current
            }
        }
    }

    @discardableResult
    private func stopObservation() -> Task<Void, Never>? {
        observationID = nil
        let task = observationTask
        observationTask = nil
        task?.cancel()
        return task
    }

    private func recordCleanupError(_ error: any Error) {
        lastCleanupError = (error as? HanlinExternalBridgeError) ?? .transportFailure
    }

    /// Called only for this scene's claimed installation, after synchronous native
    /// revocation. The P3 client's disconnect cancels operations; it does not join
    /// their effects, so only the original host callback may establish that boundary.
    private func cleanupRetiredInstallation(_ original: HanlinBridgeHostInstallation) async {
        do { try await original.client.disconnect() }
        catch {
            recordCleanupError(error)
            retirementFailure = retirementFailure ?? .bridgeCleanupFailed
        }
        if let drain = original.drainExternalAuthority {
            do { try await drain() }
            catch {
                recordCleanupError(error)
                retirementFailure = retirementFailure ?? .nativeDrainFailed
            }
        } else {
            recordCleanupError(HanlinExternalBridgeError.invalidConfiguration)
            retirementFailure = retirementFailure ?? .nativeDrainUnavailable
        }
        // A failed late/rejected factory cannot be followed by another setup attempt.
        // Never await our own retirement from inside the host callback being joined.
        if retirementFailure != nil, !retired { _ = retire() }
    }
}
