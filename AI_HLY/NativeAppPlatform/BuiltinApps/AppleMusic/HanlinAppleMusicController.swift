#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MusicKit)
import Foundation
import Observation
import HanlinScriptDeviceServices

@MainActor
@Observable
final class HanlinAppleMusicController {
    typealias Operation = @MainActor (HanlinMusicRequest) async throws -> HanlinMusicResult
    enum Activity: Equatable { case idle, refreshing, requestingAccess }

    private(set) var access = HanlinAppleMusicAccessState()
    private(set) var activity: Activity = .idle
    private(set) var errorMessage: String?

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let invoke: Operation
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var didOpen = false
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var needsRefresh = true
    @ObservationIgnored private var refreshWhenIdle = false

    var isWorking: Bool { task != nil }
    var canInteract: Bool { !session.isClosed && isVisible && isActive && !isWorking }
    var canRequestAccess: Bool { canInteract && access.canRequestAuthorization }
    var canReviewSettings: Bool { canInteract && access.shouldReviewSettings }

    /// Production uses the original host adapter and the original Music service.
    /// The operation seam supports lifetime tests; it is never decoded from a route.
    init(context: NativeAppContext, operation: Operation? = nil) throws {
        try HanlinAppleMusicRoute.validate(context.initialRoute)
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleMusicRoute.appID else {
            throw HanlinAppleMusicRoute.Failure.invalidSession
        }
        let platform = context.platform
        let host = platform.hostServices
        guard platform.appID == session.appID,
              host.context.appID?.rawValue == session.appID,
              host.context.appSessionID.rawValue == session.id.uuidString.lowercased(),
              host.context.canPresentUI else { throw HanlinAppleMusicRoute.Failure.invalidSession }
        self.session = session
        invoke = operation ?? { request in
            try request.validate()
            let parameters = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            let json = try await host.invokeApple(operationID: "music." + request.operation.rawValue,
                parametersJSON: parameters)
            // Do not replace a returned authorization acknowledgement with a
            // late cancellation before its original receipt can be inspected.
            return try JSONDecoder().decode(HanlinMusicResult.self, from: Data(json.utf8))
        }
    }

    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        let wasActive = isActive
        isVisible = visible; isForeground = foreground; isActive = active
        if !visible || !foreground {
            needsRefresh = true
            access.invalidateCurrentSnapshot()
            task?.cancel()
        } else if active && !wasActive && needsRefresh && didOpen {
            if isWorking { refreshWhenIdle = true }
            else { refresh() }
        }
        // A system authorization alert can make a scene inactive. It must not
        // cancel or replace the single native request already in progress.
    }

    func open() {
        guard !didOpen else {
            if needsRefresh && canInteract { refresh() }
            return
        }
        didOpen = true
        if canInteract { refresh() }
    }

    func refresh() {
        guard canInteract else { return }
        start(requestAuthorization: false)
    }

    /// Invoked only by the visible screen's explicit button. Opening the screen,
    /// receiving a route, returning foreground, and retrying a read never call it.
    func requestAccess() {
        guard canRequestAccess else { return }
        start(requestAuthorization: true)
    }

    func cancel() {
        isVisible = false; isActive = false
        refreshWhenIdle = false
        needsRefresh = true
        access.invalidateCurrentSnapshot()
        task?.cancel()
    }

    func waitForCurrentOperation() async { await task?.value }

    private func start(requestAuthorization: Bool) {
        guard canInteract else { return }
        let token = UUID()
        generation = token
        errorMessage = nil
        activity = requestAuthorization ? .requestingAccess : .refreshing
        needsRefresh = false
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil; self.generation = nil
                    self.activity = .idle
                    let refresh = self.refreshWhenIdle
                    self.refreshWhenIdle = false
                    if refresh && self.canInteract { self.refresh() }
                }
            }
            do {
                try self.requireCurrent(token, active: true)
                let operation: HanlinMusicOperation = requestAuthorization ? .requestAuthorization : .authorizationStatus
                let result = try await self.invoke(.init(operation: operation))
                guard self.generation == token else { throw CancellationError() }
                if requestAuthorization && result.acknowledged {
                    try self.apply(result, for: operation)
                    // An acknowledged system prompt is not undone when the view
                    // closes. Retain the receipt, withhold the stale snapshot.
                    if Task.isCancelled || self.session.isClosed || !self.isVisible || !self.isForeground {
                        self.access.invalidateCurrentSnapshot()
                        self.needsRefresh = true
                        return
                    }
                } else {
                    try self.requireCurrent(token, active: false)
                    try self.apply(result, for: operation)
                }
                guard self.access.canReadSubscription else { return }
                try self.requireCurrent(token, active: false)
                let subscription = try await self.invoke(.init(operation: .subscriptionStatus))
                try self.requireCurrent(token, active: false)
                try self.apply(subscription, for: .subscriptionStatus)
            } catch {
                guard self.generation == token else { return }
                self.access.invalidateCurrentSnapshot()
                if error is CancellationError || self.session.isClosed || !self.isVisible || !self.isForeground {
                    self.needsRefresh = true
                } else {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    private func apply(_ result: HanlinMusicResult, for operation: HanlinMusicOperation) throws {
        do { try access.apply(result, for: operation) }
        catch { throw HanlinAppleMusicRoute.Failure.invalidResponse }
    }

    private func requireCurrent(_ token: UUID, active: Bool) throws {
        try Task.checkCancellation()
        guard generation == token, !session.isClosed, isVisible, isForeground,
              !active || isActive else { throw CancellationError() }
    }
}
#endif
