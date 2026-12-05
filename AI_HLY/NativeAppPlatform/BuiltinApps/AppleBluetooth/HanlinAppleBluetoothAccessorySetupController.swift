#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import Observation

/// Presentation ownership for the original Bluetooth NativeApp. All accessory
/// work remains in the original Bluetooth service and its AccessorySetupKit call.
@MainActor
@Observable
final class HanlinAppleBluetoothAccessorySetupController {
    typealias CapabilitiesProvider = @MainActor () throws -> HanlinAppleAccessorySetupCapabilities
    typealias Operation = @MainActor (HanlinAppleAccessorySetupRequest, HanlinAppleBluetoothContext)
        async throws -> HanlinAppleAccessorySetupResult

    let initialRequest: HanlinAppleAccessorySetupRequest?
    private(set) var capabilities: HanlinAppleAccessorySetupCapabilities?
    private(set) var selectedProfileIDs: Set<String> = []
    private(set) var errorMessage: String?
    private(set) var isWorking = false
    private(set) var activeOperation: HanlinAppleAccessorySetupOperation?

    private var completedReceipt: HanlinAppleAccessorySetupResult?
    private var isVisible = false
    private var isForeground = false
    private var isActive = false
    private var needsPassiveRefresh = false

    @ObservationIgnored private let session: NativeAppSession
    @ObservationIgnored private let readCapabilities: CapabilitiesProvider
    @ObservationIgnored private let invoke: Operation
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var taskRegistration: UUID?
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var revokedGeneration: UUID?

    var canDisplayIdentity: Bool { !session.isClosed && isVisible && isForeground }
    var canInteract: Bool { canDisplayIdentity && isActive && !isWorking }

    var visibleInitialRequest: HanlinAppleAccessorySetupRequest? {
        canDisplayIdentity ? initialRequest : nil
    }

    var visibleConfiguredProfiles: [HanlinAppleAccessorySetupProfileSummary] {
        guard canDisplayIdentity else { return [] }
        return capabilities?.configuredProfiles ?? []
    }

    func canRun(_ operation: HanlinAppleAccessorySetupOperation) -> Bool {
        guard operation != .capabilities, canInteract, let capabilities,
              capabilities.platformSupported, capabilities.configurationProvided,
              capabilities.configurationValid,
              capabilities.configuredOperations.contains(operation) else { return false }
        return true
    }

    var canRunInitialRequest: Bool {
        guard let request = initialRequest, canRun(request.operation) else { return false }
        return profileIDsAreConfigured(request.profileIDs)
    }

    var canShowPicker: Bool { canRun(.showPicker) && !selectedProfileIDs.isEmpty }

    /// Closure is reflected synchronously, even before SwiftUI delivers an
    /// onChange event. Native effect and cleanup facts survive read redaction.
    var lastReceipt: HanlinAppleAccessorySetupResult? {
        guard let completedReceipt else { return nil }
        guard canDisplayIdentity else {
            return completedReceipt.redactingForContextFailure(
                HanlinAppleBluetoothRoute.Failure.invalidSession)
        }
        return completedReceipt
    }

    init(context: NativeAppContext, capabilities: CapabilitiesProvider? = nil,
         operation: Operation? = nil) throws {
        guard let route = context.initialRoute else {
            throw HanlinAppleBluetoothRoute.Failure.invalidRoute
        }
        initialRequest = try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        guard let session = context.session, !session.isClosed,
              session.appID == HanlinAppleBluetoothRoute.appID else {
            throw HanlinAppleBluetoothRoute.Failure.invalidSession
        }
        let platform = context.platform
        let original = platform.hostServices.context
        guard platform.appID == session.appID, original.appID?.rawValue == session.appID,
              original.appSessionID.rawValue == session.id.uuidString.lowercased(),
              original.canPresentUI else { throw HanlinAppleBluetoothRoute.Failure.invalidSession }
        self.session = session
        readCapabilities = capabilities ?? {
            try HanlinHostServicesBroker.shared.systemServices.accessorySetupCapabilities(context: original)
        }
        invoke = operation ?? { request, nativeContext in
            try await HanlinHostServicesBroker.shared.systemServices.executeAccessorySetup(
                request, nativeContext: nativeContext, context: original)
        }
    }

    /// Passive only. No ASAccessorySession, picker, accessory read or replay.
    func open() { refreshAvailability() }

    func refreshAvailability() {
        guard canDisplayIdentity, !isWorking else { return }
        needsPassiveRefresh = false
        do {
            let value = try readCapabilities()
            capabilities = value
            let configured = Set(value.configuredProfiles.map(\.id))
            selectedProfileIDs.formIntersection(configured)
            if !value.configurationValid { selectedProfileIDs.removeAll() }
            errorMessage = nil
        } catch {
            capabilities = nil
            selectedProfileIDs.removeAll()
            errorMessage = Self.message(for: error)
        }
    }

    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        if isForeground && !foreground { needsPassiveRefresh = true }
        isVisible = visible; isForeground = foreground; isActive = active
        if !visible || !foreground { invalidate() }
        else { refreshPendingAvailability() }
        // Apple's foreground picker/rename sheet can make the scene inactive.
        // An inactive foreground call remains current; a new action cannot start.
    }

    /// The existing View observes isWorking becoming false after the original
    /// invocation joins. Read passive facts in that live presentation context,
    /// never by bypassing cancellation inside the finished native task.
    func operationDidJoin() { refreshPendingAvailability() }

    private func refreshPendingAvailability() {
        guard needsPassiveRefresh, !isWorking, canDisplayIdentity, isActive else { return }
        needsPassiveRefresh = false
        refreshAvailabilityAfterCompletion()
    }

    /// Selection changes request data only and can use only real Host profiles.
    func selectProfile(_ identifier: String, selected: Bool) {
        guard canRun(.showPicker),
              capabilities?.configuredProfiles.contains(where: { $0.id == identifier }) == true else { return }
        if selected { selectedProfileIDs.insert(identifier) }
        else { selectedProfileIDs.remove(identifier) }
        errorMessage = nil
    }

    func beginInitialRequest() {
        guard let initialRequest else { return }
        begin(request: initialRequest)
    }

    func readAccessories() { begin(request: .init(operation: .accessories)) }

    func showPicker() {
        guard canShowPicker else { return }
        begin(request: .init(operation: .showPicker, profileIDs: selectedProfileIDs.sorted()))
    }

    /// A displayed row can propose only its exact native identifier. This
    /// helper does not execute, so removal can be explicitly reviewed first.
    func requestForAccessory(
        _ operation: HanlinAppleAccessorySetupOperation, identifier: String
    ) -> HanlinAppleAccessorySetupRequest? {
        guard [.renameAccessory, .removeAccessory].contains(operation), canRun(operation),
              let receipt = lastReceipt, receipt.contextError == nil,
              receipt.accessories.contains(where: { $0.bluetoothIdentifier == identifier }) else { return nil }
        let request = HanlinAppleAccessorySetupRequest(operation: operation, accessoryID: identifier)
        do { try request.validate(); return request }
        catch { errorMessage = Self.message(for: error); return nil }
    }

    /// Called only by an explicit action on the visible screen. The immutable
    /// request and original live context are kept for this single invocation.
    func begin(request: HanlinAppleAccessorySetupRequest) {
        guard canRun(request.operation) else { return }
        do {
            try request.validate()
            guard profileIDsAreConfigured(request.profileIDs) else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("unknown_profileID")
            }
        } catch { errorMessage = Self.message(for: error); return }

        let sealedRequest = request
        let token = UUID()
        generation = token; revokedGeneration = nil
        isWorking = true; activeOperation = request.operation
        completedReceipt = nil; errorMessage = nil
        let work = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    if let registration = self.taskRegistration { self.session.finishTask(registration) }
                    self.taskRegistration = nil; self.task = nil
                    self.generation = nil; self.revokedGeneration = nil
                    self.isWorking = false; self.activeOperation = nil
                    // A cancelled invocation cannot perform Host discovery.
                    // The current View observes this join and refreshes passive
                    // facts if it is still visible and active. No action replays.
                    self.needsPassiveRefresh = true
                }
            }
            do {
                try self.requireCurrent(token, active: true)
                let nativeContext = HanlinAppleBluetoothContext(requireCurrent: { [weak self] in
                    guard let self else { throw HanlinAppleBluetoothRoute.Failure.invalidSession }
                    try self.requireCurrent(token, active: false)
                })
                let result = try await self.invoke(sealedRequest, nativeContext)
                guard self.generation == token else { return }
                guard result.operation == sealedRequest.operation else {
                    throw HanlinAppleBluetoothRoute.Failure.invalidResponse
                }
                do {
                    try self.requireCurrent(token, active: false)
                    self.completedReceipt = result
                } catch {
                    self.completedReceipt = result.redactingForContextFailure(error)
                }
                if self.completedReceipt?.contextError != nil {
                    self.errorMessage = Self.text("contextEnded")
                }
            } catch {
                guard self.generation == token else { return }
                if !(error is CancellationError), self.canDisplayIdentity {
                    self.errorMessage = Self.message(for: error)
                }
            }
        }
        task = work
        taskRegistration = session.track(work)
    }

    func cancelCurrentOperation() {
        revokedGeneration = generation
        task?.cancel()
    }

    func cancel() {
        isVisible = false; isForeground = false; isActive = false
        invalidate()
    }

    func waitForCurrentOperation() async { await task?.value }

    func cancelAndWait() async {
        cancel()
        await task?.value
    }

    private func profileIDsAreConfigured(_ identifiers: [String]?) -> Bool {
        guard let identifiers else { return true }
        let configured = Set(capabilities?.configuredProfiles.map(\.id) ?? [])
        return identifiers.allSatisfy(configured.contains)
    }

    private func requireCurrent(_ token: UUID, active: Bool) throws {
        try Task.checkCancellation()
        guard generation == token, revokedGeneration != token,
              canDisplayIdentity, !active || isActive else {
            throw HanlinAppleBluetoothRoute.Failure.invalidSession
        }
    }

    private func invalidate() {
        revokedGeneration = generation
        task?.cancel()
        capabilities = nil
        selectedProfileIDs.removeAll()
        if let completedReceipt {
            self.completedReceipt = completedReceipt.redactingForContextFailure(
                HanlinAppleBluetoothRoute.Failure.invalidSession)
        }
    }

    private func refreshAvailabilityAfterCompletion() {
        guard canDisplayIdentity else { return }
        // Do not clear a real operation error while updating passive facts.
        do {
            let value = try readCapabilities()
            capabilities = value
            selectedProfileIDs.formIntersection(Set(value.configuredProfiles.map(\.id)))
            if !value.configurationValid { selectedProfileIDs.removeAll() }
        } catch {
            capabilities = nil
            selectedProfileIDs.removeAll()
        }
    }

    private static func message(for error: any Error) -> String {
        if let route = error as? HanlinAppleBluetoothRoute.Failure { return route.localizedDescription }
        guard let native = error as? HanlinAppleAccessorySetupError else { return text("unavailable") }
        let key: String = switch native {
        case .invalidRequest: "invalidRequest"
        case .invalidConfiguration: "unconfigured"
        case .unsupportedPlatform: "physicalDeviceRequired"
        case .requiresForeground: "foregroundRequired"
        case .nativeIdentityNotFound: "identityNotFound"
        case .ambiguousNativeIdentity: "ambiguousIdentity"
        case .responseLimitExceeded: "responseLimit"
        }
        return text(key)
    }

    private static func text(_ key: String) -> String {
        RuntimeL10n.appleNative("accessorySetupNative." + key)
    }
}
#endif
