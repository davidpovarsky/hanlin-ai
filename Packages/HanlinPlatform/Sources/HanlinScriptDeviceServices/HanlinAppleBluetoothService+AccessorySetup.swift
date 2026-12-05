import Foundation
#if canImport(CoreBluetooth)
import CoreBluetooth
#endif
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
import AccessorySetupKit
import UIKit
#endif

extension HanlinAppleBluetoothService {
    /// Passive bundle/configuration facts. This never constructs a native session
    /// or a central manager, observes a radio, prompts, scans, pairs or connects.
    public static func accessorySetupCapabilities(
        configuration: HanlinAppleAccessorySetupConfiguration? = nil,
        budget: HanlinAppleAccessorySetupBudget = .standard
    ) -> HanlinAppleAccessorySetupCapabilities {
        var supported = false
        #if os(iOS) && !targetEnvironment(macCatalyst) && !targetEnvironment(simulator) && canImport(AccessorySetupKit) && canImport(UIKit)
        if #available(iOS 18.0, *) { supported = true }
        #endif
        guard let configuration else {
            return .init(platformSupported: supported, configurationProvided: false, configuredProfileCount: 0,
                         configurationValid: false, configurationIssues: ["configuration_missing"],
                         configuredOperations: [.capabilities])
        }
        do {
            try validateAccessorySetupConfiguration(configuration, budget: budget)
            let summaries = configuration.profiles.map {
                HanlinAppleAccessorySetupProfileSummary(id: $0.identity.id, displayName: $0.identity.displayName)
            }
            return .init(platformSupported: supported, configurationProvided: true,
                         configuredProfileCount: configuration.profiles.count, configurationValid: true,
                         configurationIssues: supported ? [] : ["physical_ios_18_required"],
                         configuredOperations: supported ? HanlinAppleAccessorySetupOperation.allCases : [.capabilities],
                         configuredProfiles: summaries)
        } catch {
            let reason: String
            if case let HanlinAppleAccessorySetupError.invalidConfiguration(value) = error { reason = value }
            else if case let HanlinAppleAccessorySetupError.invalidRequest(value) = error { reason = value }
            else { reason = "configuration_invalid" }
            return .init(platformSupported: supported, configurationProvided: true,
                         configuredProfileCount: configuration.profiles.count, configurationValid: false,
                         configurationIssues: [reason], configuredOperations: [.capabilities])
        }
    }

    /// The original visible host owns user intent and the live Swift context.
    /// This is not a JSON permission, product registry or automatic GATT action.
    public static func executeAccessorySetup(
        _ request: HanlinAppleAccessorySetupRequest,
        configuration: HanlinAppleAccessorySetupConfiguration,
        context: HanlinAppleBluetoothContext,
        budget: HanlinAppleAccessorySetupBudget = .standard
    ) async throws -> HanlinAppleAccessorySetupResult {
        try request.validate(budget: budget)
        try Task.checkCancellation()
        try context.requireCurrent()
        guard request.operation != .capabilities else {
            throw HanlinAppleAccessorySetupError.invalidRequest("use_passive_capabilities")
        }
        #if os(iOS) && !targetEnvironment(macCatalyst) && !targetEnvironment(simulator) && canImport(AccessorySetupKit) && canImport(UIKit)
        if #available(iOS 18.0, *) {
            try requireAccessorySetupForeground(starting: true)
            try validateAccessorySetupConfiguration(configuration, budget: budget)
            if let ids = request.profileIDs {
                let configured = Set(configuration.profiles.map(\.identity.id))
                guard ids.allSatisfy({ configured.contains($0) }) else {
                    throw HanlinAppleAccessorySetupError.invalidConfiguration("unknown_profileID")
                }
            }
            try Task.checkCancellation()
            try context.requireCurrent()
            let invocation = HanlinAppleAccessorySetupInvocation(
                request: request, configuration: configuration, context: context, budget: budget)
            return await withTaskCancellationHandler {
                await invocation.run()
            } onCancel: {
                Task { @MainActor in invocation.cancel() }
            }
        }
        #endif
        throw HanlinAppleAccessorySetupError.unsupportedPlatform
    }

    static func validateAccessorySetupConfiguration(
        _ configuration: HanlinAppleAccessorySetupConfiguration,
        budget: HanlinAppleAccessorySetupBudget
    ) throws {
        try budget.validate()
        guard !configuration.profiles.isEmpty, configuration.profiles.count <= budget.maximumProfiles else {
            throw HanlinAppleAccessorySetupError.invalidConfiguration("profile_count")
        }
        // Count admission precedes the identity array allocation.
        let identities = configuration.profiles.map(\.identity)
        try HanlinAppleAccessorySetupConfigurationValidation.validate(
            identities, info: Bundle.main.infoDictionary ?? [:], budget: budget)
        #if os(iOS) && canImport(UIKit)
        for profile in configuration.profiles {
            let size = profile.productImage.size
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("product_image")
            }
        }
        #endif
    }
}

/// Shared admission used by the actual Bundle path. It neither creates a native
/// session nor accepts caller JSON as a trusted host configuration.
enum HanlinAppleAccessorySetupConfigurationValidation {
    static func validate(_ profiles: [HanlinAppleAccessorySetupProfileIdentity],
                         info: [String: Any], budget: HanlinAppleAccessorySetupBudget) throws {
        try budget.validate()
        guard !profiles.isEmpty, profiles.count <= budget.maximumProfiles else {
            throw HanlinAppleAccessorySetupError.invalidConfiguration("profile_count")
        }
        var remaining = budget.maximumTotalTextBytes
        var ids = Set<String>()
        for profile in profiles {
            try profile.validate(budget: budget, remaining: &remaining)
            guard ids.insert(profile.id).inserted else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("duplicate_profileID")
            }
        }
        func declared(_ key: String) throws -> [String] {
            guard let raw = info[key] as? NSArray, raw.count <= budget.maximumProfiles else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("bundle_" + key)
            }
            var values: [String] = []
            values.reserveCapacity(raw.count)
            for item in raw {
                guard let value = item as? String else {
                    throw HanlinAppleAccessorySetupError.invalidConfiguration("bundle_" + key)
                }
                try budget.consume(value, remaining: &remaining)
                values.append(value)
            }
            return values
        }
        let supports = try declared("NSAccessorySetupKitSupports")
        guard supports.contains("Bluetooth") else {
            throw HanlinAppleAccessorySetupError.invalidConfiguration("bundle_bluetooth_support")
        }
        let services = try declared("NSAccessorySetupBluetoothServices")
        let names = try declared("NSAccessorySetupBluetoothNames")
        let companies = try declared("NSAccessorySetupBluetoothCompanyIdentifiers")
        for service in services {
            guard [4, 36].contains(service.utf8.count),
                  HanlinAppleBluetoothRequest.isBluetoothUUID(service) else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("bundle_service_uuid")
            }
        }
        for company in companies {
            guard company.utf8.count == 4, company.utf8.allSatisfy({
                (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
            }), UInt16(company, radix: 16) != nil else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("bundle_company_identifier")
            }
        }
        for profile in profiles {
            guard services.contains(where: { equivalentService($0, profile.bluetoothServiceUUID) }),
                  names.contains(profile.bluetoothNameSubstring) else {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("undeclared_profile_filter")
            }
            if let company = profile.bluetoothCompanyIdentifier,
               !companies.contains(where: { UInt16($0, radix: 16) == company }) {
                throw HanlinAppleAccessorySetupError.invalidConfiguration("undeclared_company_identifier")
            }
        }
    }

    static func equivalentService(_ lhs: String, _ rhs: String) -> Bool {
        #if canImport(CoreBluetooth)
        CBUUID(string: lhs) == CBUUID(string: rhs)
        #else
        lhs.caseInsensitiveCompare(rhs) == .orderedSame
        #endif
    }
}

/// Value observations from the real callback path. First termination and later
/// acknowledgements are independent; tests exercise this same projection.
struct HanlinAppleAccessorySetupObservation: Sendable {
    var terminal: HanlinAppleAccessorySetupTermination?
    var activationObserved = false
    var actionSubmitted = false
    var completionObserved = false
    var completionError: HanlinAppleBluetoothNativeError?
    var nativeError: HanlinAppleBluetoothNativeError?
    var contextError: HanlinAppleBluetoothNativeError?
    var pickerPresented = false
    var pickerDismissed = false
    var invalidationRequested = false
    var invalidationObserved = false
    var cleanupDeadlineExpired = false
    var responseLimitExceeded = false
    var accessoryAddedObserved = false
    var accessoryChangedObserved = false
    var accessoryRemovedObserved = false

    mutating func finish(_ cause: HanlinAppleAccessorySetupTermination,
                         error: HanlinAppleBluetoothNativeError? = nil) {
        if cause == .responseLimitExceeded { responseLimitExceeded = true }
        if terminal == nil { terminal = cause }
        if nativeError == nil { nativeError = error }
    }
    mutating func completed(_ error: HanlinAppleBluetoothNativeError?) {
        guard !completionObserved else { return }
        completionObserved = true
        completionError = error
    }
    mutating func observed(_ kind: HanlinAppleAccessorySetupEventKind) {
        switch kind {
        case .activated: activationObserved = true
        case .invalidated: invalidationObserved = true
        case .accessoryAdded: accessoryAddedObserved = true
        case .accessoryChanged: accessoryChangedObserved = true
        case .accessoryRemoved: accessoryRemovedObserved = true
        case .pickerPresented: pickerPresented = true
        case .pickerDismissed: pickerDismissed = true
        default: break
        }
    }

    func result(request: HanlinAppleAccessorySetupRequest, startedAt: Date, finishedAt: Date,
                sessionCreated: Bool, accessories: [HanlinAppleAccessorySetupAccessory],
                events: [HanlinAppleAccessorySetupEvent]) -> HanlinAppleAccessorySetupResult {
        .init(operation: request.operation, termination: terminal ?? .failed,
              startedAt: startedAt, finishedAt: finishedAt, sessionCreated: sessionCreated,
              activationObserved: activationObserved, actionSubmitted: actionSubmitted,
              completionObserved: completionObserved, pickerPresented: pickerPresented, pickerDismissed: pickerDismissed,
              invalidationRequested: invalidationRequested, invalidationObserved: invalidationObserved,
              cleanupDeadlineExpired: cleanupDeadlineExpired, responseLimitExceeded: responseLimitExceeded,
              accessoryAddedObserved: accessoryAddedObserved,
              accessoryChangedObserved: accessoryChangedObserved, accessoryRemovedObserved: accessoryRemovedObserved,
              targetAccessoryID: contextError == nil ? request.accessoryID : nil,
              accessories: contextError == nil ? accessories : [], events: contextError == nil ? events : [],
              nativeError: nativeError, completionError: completionError, contextError: contextError)
    }
}

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
extension HanlinAppleBluetoothService {
    static func requireAccessorySetupForeground(starting: Bool) throws {
        guard !Bundle.main.bundleURL.pathExtension.lowercased().elementsEqual("appex"),
              starting ? UIApplication.shared.applicationState == .active
                       : UIApplication.shared.applicationState != .background else {
            throw HanlinAppleAccessorySetupError.requiresForeground
        }
    }

    @available(iOS 18.0, *)
    static func accessorySetupDisplayItem(_ profile: HanlinAppleAccessorySetupProfile) -> ASPickerDisplayItem {
        let identity = profile.identity
        let descriptor = ASDiscoveryDescriptor()
        descriptor.bluetoothServiceUUID = CBUUID(string: identity.bluetoothServiceUUID)
        descriptor.bluetoothNameSubstring = identity.bluetoothNameSubstring
        if let company = identity.bluetoothCompanyIdentifier {
            descriptor.bluetoothCompanyIdentifier = ASBluetoothCompanyIdentifier(rawValue: company)
        }
        if identity.supportsLEPairing { descriptor.supportedOptions = [.bluetoothPairingLE] }
        // No confirmAuthorization, implicit GATT access, Wi-Fi, migration or
        // finish-in-app option. Those require a separately implemented workflow.
        return ASPickerDisplayItem(name: identity.displayName, productImage: profile.productImage, descriptor: descriptor)
    }
}

@available(iOS 18.0, *)
@MainActor
private final class HanlinAppleAccessorySetupInvocation {
    let request: HanlinAppleAccessorySetupRequest
    let configuration: HanlinAppleAccessorySetupConfiguration
    let context: HanlinAppleBluetoothContext
    let budget: HanlinAppleAccessorySetupBudget
    let startedAt = Date()
    var observation = HanlinAppleAccessorySetupObservation()
    var session: ASAccessorySession?
    var target: ASAccessory?
    var displayItems: [ASPickerDisplayItem] = []
    var sessionCreated = false
    var beganOperation = false
    var continuation: CheckedContinuation<HanlinAppleAccessorySetupResult, Never>?
    var timeoutTask: Task<Void, Never>?
    var cleanupTask: Task<Void, Never>?
    var accessories: [HanlinAppleAccessorySetupAccessory] = []
    var events: [HanlinAppleAccessorySetupEvent] = []
    var remainingOutputText: Int

    init(request: HanlinAppleAccessorySetupRequest, configuration: HanlinAppleAccessorySetupConfiguration,
         context: HanlinAppleBluetoothContext, budget: HanlinAppleAccessorySetupBudget) {
        self.request = request; self.configuration = configuration; self.context = context; self.budget = budget
        remainingOutputText = budget.maximumTotalTextBytes
    }

    func run() async -> HanlinAppleAccessorySetupResult {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            if Task.isCancelled || observation.terminal == .cancelled {
                observation.finish(.cancelled)
                finalize()
                return
            }
            guard current(starting: true) else { finalize(); return }
            let native = ASAccessorySession()
            session = native
            sessionCreated = true
            timeoutTask = Task { @MainActor [weak self, budget, request] in
                do { try await Task.sleep(nanoseconds: budget.nanoseconds(request.effectiveTimeout(budget: budget))) }
                catch { return }
                self?.finish(.timedOut)
            }
            // ASAccessorySession.h explicitly guarantees this event handler's
            // supplied queue. Completion handlers have no such queue guarantee.
            native.activate(on: .main) { [weak self] event in
                MainActor.assumeIsolated { self?.event(event) }
            }
        }
    }

    func cancel() {
        observation.finish(.cancelled)
        if continuation != nil { beginCleanup() }
    }

    @discardableResult
    func current(starting: Bool = false) -> Bool {
        do {
            try context.requireCurrent()
            try HanlinAppleBluetoothService.requireAccessorySetupForeground(starting: starting)
            return true
        } catch {
            if observation.contextError == nil { observation.contextError = .init(error) }
            observation.finish(.contextInvalidated)
            return false
        }
    }

    func event(_ event: ASAccessoryEvent) {
        guard continuation != nil else { return }
        let kind = Self.eventKind(event.eventType)
        observation.observed(kind)
        let error = event.error.map(HanlinAppleBluetoothNativeError.init)
        if observation.nativeError == nil { observation.nativeError = error }
        // Effect and invalidation facts survive context revocation. Identity
        // payloads are read only after revalidating the original current host.
        let admitted = current()
        if admitted {
            do {
                guard events.count < budget.maximumEvents else {
                    throw HanlinAppleAccessorySetupError.responseLimitExceeded
                }
                let accessory = try event.accessory.flatMap(project)
                events.append(.init(kind: kind, nativeTypeRawValue: String(event.eventType.rawValue),
                                    receivedAt: Date(), accessory: accessory, nativeError: error))
            } catch {
                observation.finish(.responseLimitExceeded)
            }
        }
        if kind == .invalidated {
            observation.finish(.nativeInvalidated, error: error)
            finalize()
            return
        }
        guard admitted else { beginCleanup(); return }
        if error != nil || kind == .setupFailed {
            observation.finish(.failed, error: error)
        }
        if observation.terminal != nil { beginCleanup(); return }
        if kind == .activated { performOperation() }
    }

    func performOperation() {
        guard !beganOperation, observation.terminal == nil, let session else { return }
        beganOperation = true
        guard current() else { beginCleanup(); return }
        do {
            switch request.operation {
            case .capabilities:
                throw HanlinAppleAccessorySetupError.invalidRequest("use_passive_capabilities")
            case .accessories:
                try snapshot()
                finish(.completed)
            case .showPicker:
                let selected = Set(request.profileIDs ?? [])
                displayItems = configuration.profiles.filter { selected.contains($0.identity.id) }
                    .map(HanlinAppleBluetoothService.accessorySetupDisplayItem)
                // IDs were strictly validated against the immutable configuration
                // before creating this session. There is no discover-all default.
                guard displayItems.count == selected.count, !displayItems.isEmpty else {
                    throw HanlinAppleAccessorySetupError.invalidConfiguration("unknown_profileID")
                }
                observation.actionSubmitted = true
                session.showPicker(for: displayItems, completionHandler: completionHandler())
            case .renameAccessory, .removeAccessory:
                let nativeAccessories = session.accessories
                guard nativeAccessories.count <= budget.maximumAccessories else {
                    throw HanlinAppleAccessorySetupError.responseLimitExceeded
                }
                guard let text = request.accessoryID, let id = UUID(uuidString: text) else {
                    throw HanlinAppleAccessorySetupError.invalidRequest("accessoryID")
                }
                let matches = nativeAccessories.filter { $0.bluetoothIdentifier == id }
                guard !matches.isEmpty else { throw HanlinAppleAccessorySetupError.nativeIdentityNotFound }
                guard matches.count == 1, let accessory = matches.first else {
                    throw HanlinAppleAccessorySetupError.ambiguousNativeIdentity
                }
                target = accessory
                observation.actionSubmitted = true
                if request.operation == .renameAccessory {
                    session.renameAccessory(accessory, options: [], completionHandler: completionHandler())
                } else {
                    session.removeAccessory(accessory, completionHandler: completionHandler())
                }
            }
        } catch {
            finish(error as? HanlinAppleAccessorySetupError == .responseLimitExceeded
                   ? .responseLimitExceeded : .failed, error: .init(error))
        }
    }

    func completionHandler() -> @Sendable ((any Error)?) -> Void {
        { [weak self] error in
            let receiptError = error.map(HanlinAppleBluetoothNativeError.init)
            let userCancelled = error.map {
                let value = $0 as NSError
                return value.domain == ASErrorDomain && value.code == ASError.Code.userCancelled.rawValue
            } ?? false
            // Only immutable Sendable observations cross the unspecified native
            // completion queue. No MainActor.assumeIsolated here.
            Task { @MainActor [weak self] in self?.completed(receiptError, userCancelled: userCancelled) }
        }
    }

    func completed(_ error: HanlinAppleBluetoothNativeError?, userCancelled: Bool) {
        guard continuation != nil else { return }
        observation.completed(error)
        let admitted = current()
        if admitted {
            do { try snapshot() }
            catch { observation.finish(.responseLimitExceeded) }
        }
        observation.finish(userCancelled ? .cancelled : error == nil ? .completed : .failed, error: error)
        beginCleanup()
    }

    func project(_ accessory: ASAccessory) throws -> HanlinAppleAccessorySetupAccessory? {
        guard let id = accessory.bluetoothIdentifier else { return nil }
        let name = accessory.displayName
        try budget.consume(name, remaining: &remainingOutputText)
        let identifier = id.uuidString
        try budget.consume(identifier, remaining: &remainingOutputText)
        let state: HanlinAppleAccessorySetupAuthorizationState
        switch accessory.state {
        case .unauthorized: state = .unauthorized
        case .awaitingAuthorization: state = .awaitingAuthorization
        case .authorized: state = .authorized
        @unknown default: state = .unknown
        }
        return .init(bluetoothIdentifier: identifier, displayName: name, authorization: state,
                     nativeStateRawValue: String(accessory.state.rawValue))
    }

    func snapshot() throws {
        guard let session else { return }
        let native = session.accessories
        guard native.count <= budget.maximumAccessories else {
            throw HanlinAppleAccessorySetupError.responseLimitExceeded
        }
        var values: [HanlinAppleAccessorySetupAccessory] = []
        values.reserveCapacity(native.count)
        for accessory in native {
            if let value = try project(accessory) { values.append(value) }
        }
        accessories = values
    }

    func finish(_ cause: HanlinAppleAccessorySetupTermination,
                error: HanlinAppleBluetoothNativeError? = nil) {
        observation.finish(cause, error: error)
        beginCleanup()
    }

    func beginCleanup() {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard continuation != nil else { return }
        guard let session else { finalize(); return }
        if observation.invalidationObserved { finalize(); return }
        guard !observation.invalidationRequested else { return }
        observation.invalidationRequested = true
        cleanupTask = Task { @MainActor [weak self, budget] in
            do { try await Task.sleep(nanoseconds: budget.nanoseconds(budget.cleanupTimeoutSeconds)) }
            catch { return }
            guard let self, self.continuation != nil else { return }
            self.observation.cleanupDeadlineExpired = true
            self.finalize()
        }
        // Install the bounded join before invalidation can synchronously callback.
        session.invalidate()
    }

    func finalize() {
        guard let continuation else { return }
        _ = current()
        timeoutTask?.cancel(); timeoutTask = nil
        cleanupTask?.cancel(); cleanupTask = nil
        self.continuation = nil
        let result = observation.result(request: request, startedAt: startedAt, finishedAt: Date(),
                                        sessionCreated: sessionCreated, accessories: accessories, events: events)
        // Native session, exact target and native item assets stay alive through
        // observed invalidation or the explicit bounded cleanup deadline.
        session = nil; target = nil; displayItems = []
        continuation.resume(returning: result)
    }

    static func eventKind(_ type: ASAccessoryEventType) -> HanlinAppleAccessorySetupEventKind {
        switch type {
        case .activated: .activated
        case .invalidated: .invalidated
        case .accessoryAdded: .accessoryAdded
        case .accessoryChanged: .accessoryChanged
        case .accessoryRemoved: .accessoryRemoved
        case .pickerDidPresent: .pickerPresented
        case .pickerDidDismiss: .pickerDismissed
        case .pickerSetupFailed: .setupFailed
        case .pickerSetupPairing: .pairing
        case .pickerSetupRename: .rename
        default: .other
        }
    }
}
#endif
