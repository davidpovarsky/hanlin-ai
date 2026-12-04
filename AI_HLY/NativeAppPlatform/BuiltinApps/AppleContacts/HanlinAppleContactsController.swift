#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import Contacts
import Foundation
import HanlinScriptDeviceServices
import Observation

@MainActor
@Observable
final class HanlinAppleContactsController {
    typealias ReadOperation = @MainActor (HanlinAppleContactPresentationRequest) async throws -> HanlinAppleContactPresentation
    typealias AccessOperation = @MainActor () async throws -> HanlinContactOperationResult
    typealias StatusProvider = @MainActor () -> String
    enum Activity: Equatable { case idle, reading, requestingAccess }

    private(set) var selected: HanlinAppleContactPresentationRequest?
    private(set) var presentation: HanlinAppleContactPresentation?
    private(set) var authorizationStatus: String?
    private(set) var lastAccessRequestStatus: String?
    private(set) var activity = Activity.idle
    private(set) var errorMessage: String?

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let readContact: ReadOperation
    @ObservationIgnored private let requestAuthorization: AccessOperation
    @ObservationIgnored private let currentStatus: StatusProvider
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var didOpen = false
    @ObservationIgnored private var needsRefresh = true
    @ObservationIgnored private var refreshWhenIdle = false

    var isWorking: Bool { task != nil }
    var canInteract: Bool { !session.isClosed && isVisible && isActive && !isWorking }
    var hasStoreAccess: Bool { ["authorized", "limited"].contains(authorizationStatus ?? "") }
    var canChoose: Bool { canInteract && hasStoreAccess }
    var canManageLimitedAccess: Bool { canInteract && authorizationStatus == "limited" }
    var canRequestAccess: Bool { canInteract && authorizationStatus == "notDetermined" }
    var canReviewSettings: Bool {
        canInteract && ["denied", "restricted", "limited"].contains(authorizationStatus ?? "")
    }

    /// Injectable operations are native lifecycle-test seams, never route fields.
    init(context: NativeAppContext, read: ReadOperation? = nil, requestAccess: AccessOperation? = nil,
         status: StatusProvider? = nil) throws {
        selected = try HanlinAppleContactsRoute.request(from: context.initialRoute)
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleContactsRoute.appID else {
            throw HanlinAppleContactsRoute.Failure.invalidSession
        }
        let platform = context.platform
        let host = platform.hostServices
        guard platform.appID == session.appID, host.context.appID?.rawValue == session.appID,
              host.context.appSessionID.rawValue == session.id.uuidString.lowercased(),
              host.context.canPresentUI else { throw HanlinAppleContactsRoute.Failure.invalidSession }
        self.session = session
        currentStatus = status ?? { HanlinAppleContactsService.authorizationStatus }
        readContact = read ?? { request in
            try await HanlinHostServicesBroker.shared.systemServices.prepareContactPresentation(
                request, context: host.context)
        }
        requestAuthorization = requestAccess ?? {
            guard let usage = Bundle.main.object(forInfoDictionaryKey: "NSContactsUsageDescription") as? String,
                  !usage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleContactsRoute.Failure.unavailable
            }
            let json = try await host.invokeApple(operationID: "contacts.request_access")
            return try JSONDecoder().decode(HanlinContactOperationResult.self, from: Data(json.utf8))
        }
    }

    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        let becameActive = active && !isActive
        isVisible = visible; isForeground = foreground; isActive = active
        if !visible || !foreground {
            invalidateSnapshot()
        } else if becameActive && didOpen && needsRefresh {
            if isWorking { refreshWhenIdle = true }
            else { refresh() }
        }
        // Apple's permission and access-management UI may make the scene
        // inactive. Only closing or actual backgrounding invalidates it.
    }

    func open() {
        didOpen = true
        if needsRefresh && canInteract { refresh() }
    }

    func refresh() {
        guard canInteract else { needsRefresh = true; return }
        presentation = nil; errorMessage = nil
        authorizationStatus = currentStatus()
        needsRefresh = false
        guard let selected, hasStoreAccess else { return }
        start(reading: selected, requestAccess: false)
    }

    func requestAccess() {
        guard canInteract else { return }
        authorizationStatus = currentStatus()
        guard canRequestAccess else { return }
        start(reading: nil, requestAccess: true)
    }

    func selectFromPicker(identifier: String) {
        guard canInteract else { return }
        // CNContactPicker supplies a one-time snapshot, not a persistent store
        // grant. Keep only its ID and refetch it through the original service.
        authorizationStatus = currentStatus()
        guard hasStoreAccess else {
            presentation = nil; needsRefresh = true
            errorMessage = HanlinAppleContactsRoute.Failure.contactUnavailable.localizedDescription
            return
        }
        do {
            selected = try .init(identifier: identifier)
            refresh()
        } catch {
            presentation = nil
            errorMessage = HanlinAppleContactsRoute.Failure.invalidRoute.localizedDescription
        }
    }

    func storeDidChange() {
        invalidateSnapshot()
        if didOpen && isVisible && isForeground && isActive {
            if isWorking { refreshWhenIdle = true }
            else { refresh() }
        }
    }

    func limitedAccessPickerDidDismiss(newlyAvailableIdentifiers: [String]) {
        // This callback lists additions only. An empty array can still mean
        // access was removed. Never infer permission or cancellation from it.
        _ = newlyAvailableIdentifiers
        storeDidChange()
    }

    func cancel() {
        isVisible = false; isForeground = false; isActive = false
        refreshWhenIdle = false
        invalidateSnapshot()
    }

    func waitForCurrentOperation() async { await task?.value }

    private func invalidateSnapshot() {
        presentation = nil; authorizationStatus = nil
        needsRefresh = true
        task?.cancel()
    }

    private func start(reading request: HanlinAppleContactPresentationRequest?, requestAccess: Bool) {
        guard canInteract else { return }
        presentation = nil; errorMessage = nil; needsRefresh = false
        let token = UUID()
        generation = token
        activity = requestAccess ? .requestingAccess : .reading
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil; self.generation = nil; self.activity = .idle
                    let refresh = self.refreshWhenIdle
                    self.refreshWhenIdle = false
                    if refresh && self.canInteract { self.refresh() }
                }
            }
            do {
                try self.requireCurrent(token)
                if requestAccess {
                    let result = try await self.requestAuthorization()
                    guard result.operation == .requestAccess else {
                        throw HanlinAppleContactsRoute.Failure.invalidResponse
                    }
                    // The native permission result is not undone by a late
                    // cancellation. It never authorizes a stale contact view.
                    self.lastAccessRequestStatus = result.authorizationStatus
                    try self.requireCurrent(token)
                    self.authorizationStatus = self.currentStatus()
                    self.needsRefresh = true
                    self.refreshWhenIdle = true
                } else if let request {
                    let prepared = try await self.readContact(request)
                    try self.requireCurrent(token)
                    self.authorizationStatus = self.currentStatus()
                    guard self.hasStoreAccess, prepared.request == request else {
                        throw HanlinAppleContactsRoute.Failure.contactUnavailable
                    }
                    self.presentation = prepared
                }
            } catch {
                guard self.generation == token else { return }
                self.presentation = nil
                if error is CancellationError || self.session.isClosed || !self.isVisible || !self.isForeground {
                    self.authorizationStatus = nil; self.needsRefresh = true
                } else {
                    self.authorizationStatus = self.currentStatus()
                    self.errorMessage = (requestAccess ? HanlinAppleContactsRoute.Failure.unavailable
                        : HanlinAppleContactsRoute.Failure.contactUnavailable).localizedDescription
                }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    private func requireCurrent(_ token: UUID) throws {
        try Task.checkCancellation()
        guard generation == token, !session.isClosed, isVisible, isForeground else {
            throw CancellationError()
        }
    }
}
#endif
