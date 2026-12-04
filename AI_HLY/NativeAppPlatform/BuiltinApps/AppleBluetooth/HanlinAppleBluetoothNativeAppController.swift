#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import Observation

/// Editor state is request data only. Every explicit action produces a new
/// validated value; editing it cannot change an already-running native request.
struct HanlinAppleBluetoothRequestDraft: Equatable {
    var operation: HanlinAppleBluetoothOperation = .scan
    var timeoutSeconds = ""
    var peripheralID = ""
    var serviceUUIDs = ""
    var serviceUUID = ""
    var characteristicUUID = ""
    var valueBase64 = ""
    var maximumResults = ""
    var maximumValues = ""

    init(request: HanlinAppleBluetoothRequest? = nil) {
        guard let request else { return }
        operation = request.operation
        timeoutSeconds = request.timeoutSeconds.map { String($0) } ?? ""
        peripheralID = request.peripheralID ?? ""
        serviceUUIDs = request.serviceUUIDs?.joined(separator: ", ") ?? ""
        serviceUUID = request.serviceUUID ?? ""
        characteristicUUID = request.characteristicUUID ?? ""
        valueBase64 = request.valueBase64 ?? ""
        maximumResults = request.maximumResults.map { String($0) } ?? ""
        maximumValues = request.maximumValues.map { String($0) } ?? ""
    }

    func request() throws -> HanlinAppleBluetoothRequest {
        // Check the original native wire ceiling before trimming, splitting or
        // making copies of any user-controlled editor strings.
        var remaining = HanlinAppleBluetoothBudget.standard.maximumWireBytes
        for text in [timeoutSeconds, peripheralID, serviceUUIDs, serviceUUID,
                     characteristicUUID, valueBase64, maximumResults, maximumValues] {
            let bytes = text.utf8.count
            guard bytes <= remaining else { throw HanlinAppleBluetoothError.invalidRequest("editor_bytes") }
            remaining -= bytes
        }
        let timeoutText = clean(timeoutSeconds)
        let timeout: Double?
        if timeoutText.isEmpty { timeout = nil }
        else {
            guard let value = Double(timeoutText) else {
                throw HanlinAppleBluetoothError.invalidRequest("timeoutSeconds")
            }
            timeout = value
        }
        let result: HanlinAppleBluetoothRequest
        switch operation {
        case .capabilities:
            throw HanlinAppleBluetoothRoute.Failure.invalidRoute
        case .requestAuthorization:
            result = .init(operation: operation, timeoutSeconds: timeout)
        case .scan:
            result = .init(operation: operation, timeoutSeconds: timeout,
                serviceUUIDs: try requiredServiceUUIDs(), maximumResults: try integer(maximumResults))
        case .discover:
            result = .init(operation: operation, timeoutSeconds: timeout,
                peripheralID: clean(peripheralID), serviceUUIDs: try requiredServiceUUIDs())
        case .readCharacteristic:
            result = .init(operation: operation, timeoutSeconds: timeout,
                peripheralID: clean(peripheralID), serviceUUID: clean(serviceUUID),
                characteristicUUID: clean(characteristicUUID))
        case .writeCharacteristic:
            result = .init(operation: operation, timeoutSeconds: timeout,
                peripheralID: clean(peripheralID), serviceUUID: clean(serviceUUID),
                characteristicUUID: clean(characteristicUUID), valueBase64: clean(valueBase64))
        case .observeCharacteristic:
            result = .init(operation: operation, timeoutSeconds: timeout,
                peripheralID: clean(peripheralID), serviceUUID: clean(serviceUUID),
                characteristicUUID: clean(characteristicUUID), maximumValues: try integer(maximumValues))
        }
        try result.validate()
        return result
    }

    private func requiredServiceUUIDs() throws -> [String] {
        let values = serviceUUIDs.split(whereSeparator: { $0 == "," || $0.isWhitespace })
        guard !values.isEmpty, values.count <= HanlinAppleBluetoothBudget.standard.maximumServiceUUIDs else {
            throw HanlinAppleBluetoothError.invalidRequest("serviceUUIDs")
        }
        return values.map(String.init)
    }
    private func integer(_ text: String) throws -> Int? {
        let text = clean(text)
        guard !text.isEmpty else { return nil }
        guard let value = Int(text) else { throw HanlinAppleBluetoothError.invalidRequest("count") }
        return value
    }
    private func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

@MainActor
@Observable
final class HanlinAppleBluetoothNativeAppController {
    typealias CapabilitiesProvider = @MainActor () throws -> HanlinAppleBluetoothCapabilities
    typealias Operation = @MainActor (HanlinAppleBluetoothRequest, HanlinAppleBluetoothContext)
        async throws -> HanlinAppleBluetoothResult

    let initialRequest: HanlinAppleBluetoothRequest?
    var draft: HanlinAppleBluetoothRequestDraft
    private(set) var capabilities: HanlinAppleBluetoothCapabilities?
    private(set) var errorMessage: String?
    private(set) var isWorking = false
    private(set) var activeOperation: HanlinAppleBluetoothOperation?
    private var completedReceipt: HanlinAppleBluetoothResult?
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

    var canInteract: Bool { !session.isClosed && isVisible && isForeground && isActive && !isWorking }

    func canRun(_ operation: HanlinAppleBluetoothOperation) -> Bool {
        guard operation != .capabilities, canInteract, let capabilities,
              capabilities.frameworkAvailable, capabilities.usageDescriptionPresent else { return false }
        switch capabilities.authorization {
        case .allowedAlways: return true
        case .notDetermined: return operation == .requestAuthorization
        default: return false
        }
    }

    /// Synchronous session closure withholds prior read identities and values,
    /// even before SwiftUI sends its lifecycle event. Real write receipts survive.
    var lastReceipt: HanlinAppleBluetoothResult? {
        guard let completedReceipt else { return nil }
        guard !session.isClosed, isVisible, isForeground else {
            return HanlinSystemServicesBroker.bluetoothReceipt(
                completedReceipt, afterContextFailure: HanlinAppleBluetoothRoute.Failure.invalidSession)
        }
        return completedReceipt
    }

    init(context: NativeAppContext, capabilities: CapabilitiesProvider? = nil,
         operation: Operation? = nil) throws {
        initialRequest = try HanlinAppleBluetoothRoute.request(from: context.initialRoute)
        draft = .init(request: initialRequest)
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
            try HanlinHostServicesBroker.shared.systemServices.bluetoothCapabilities(context: original)
        }
        invoke = operation ?? { request, nativeContext in
            try await HanlinHostServicesBroker.shared.systemServices.executeBluetooth(
                request, nativeContext: nativeContext, context: original)
        }
    }

    func open() { refreshAvailability() }

    func refreshAvailability() {
        guard !session.isClosed, isVisible, isForeground, !isWorking else { return }
        needsPassiveRefresh = false
        do { capabilities = try readCapabilities(); errorMessage = nil }
        catch { capabilities = nil; errorMessage = Self.message(for: error) }
    }

    func presentationChanged(visible: Bool, foreground: Bool, active: Bool) {
        isVisible = visible; isForeground = foreground; isActive = active
        if !visible || !foreground { invalidate() }
        else { refreshPendingAvailability() }
        // The native authorization sheet may make the scene inactive. Only a
        // new explicit action requires active; background still cancels the call.
    }

    /// The original View calls this after isWorking becomes false. A cancelled
    /// native task cannot perform Host discovery from its own defer; the live
    /// presentation refreshes passive facts after that task has joined.
    func operationDidJoin() { refreshPendingAvailability() }

    private func refreshPendingAvailability() {
        guard needsPassiveRefresh, canInteract else { return }
        needsPassiveRefresh = false
        // Preserve any operation error and the actual, possibly redacted receipt.
        do { capabilities = try readCapabilities() }
        catch { capabilities = nil }
    }

    func beginInitialRequest() {
        guard let initialRequest else { return }
        begin(request: initialRequest)
    }

    func beginDraft() {
        guard canInteract else { return }
        do { begin(request: try draft.request()) }
        catch { errorMessage = Self.message(for: error) }
    }

    func requestAuthorization() { begin(request: .init(operation: .requestAuthorization)) }

    /// Called only by visible action buttons. No launch, refresh, result or
    /// scene transition starts a native manager or repeats an operation.
    func begin(request: HanlinAppleBluetoothRequest) {
        guard canRun(request.operation) else { return }
        do { try request.validate() }
        catch { errorMessage = Self.message(for: error); return }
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
                    // This is a passive status read, never another native operation.
                    if Task.isCancelled {
                        self.needsPassiveRefresh = true
                    } else if !self.session.isClosed, self.isVisible, self.isForeground {
                        self.needsPassiveRefresh = false
                        do { self.capabilities = try self.readCapabilities() }
                        catch { self.capabilities = nil }
                    }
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
                    self.completedReceipt = HanlinSystemServicesBroker.bluetoothReceipt(
                        result, afterContextFailure: error)
                }
                if self.completedReceipt?.contextError != nil { self.errorMessage = Self.text("sessionEnded") }
            } catch {
                guard self.generation == token else { return }
                if !(error is CancellationError), !self.session.isClosed,
                   self.isVisible, self.isForeground { self.errorMessage = Self.message(for: error) }
            }
        }
        task = work; taskRegistration = session.track(work)
    }

    /// Selecting a displayed native identifier changes editor data only.
    func selectPeripheral(_ identifier: String) {
        guard canInteract, let receipt = lastReceipt, receipt.contextError == nil,
              receipt.peripherals.contains(where: { $0.identifier == identifier }) else { return }
        draft.peripheralID = identifier
        draft.operation = .discover
        errorMessage = nil
    }

    func selectCharacteristic(serviceUUID: String, characteristicUUID: String) {
        guard canInteract, let receipt = lastReceipt, receipt.contextError == nil,
              let peripheral = receipt.peripheralID,
              receipt.services.contains(where: { service in
                  service.uuid == serviceUUID && service.characteristics.contains(where: { $0.uuid == characteristicUUID })
              }) else { return }
        draft.peripheralID = peripheral; draft.serviceUUID = serviceUUID
        draft.characteristicUUID = characteristicUUID
        draft.operation = .readCharacteristic
        errorMessage = nil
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

    private func requireCurrent(_ token: UUID, active: Bool) throws {
        try Task.checkCancellation()
        guard generation == token, revokedGeneration != token, !session.isClosed,
              isVisible, isForeground, !active || isActive else {
            throw HanlinAppleBluetoothRoute.Failure.invalidSession
        }
    }

    private func invalidate() {
        needsPassiveRefresh = true
        revokedGeneration = generation
        task?.cancel(); capabilities = nil
        if let completedReceipt {
            self.completedReceipt = HanlinSystemServicesBroker.bluetoothReceipt(
                completedReceipt, afterContextFailure: HanlinAppleBluetoothRoute.Failure.invalidSession)
        }
    }

    private static func message(for error: any Error) -> String {
        if let route = error as? HanlinAppleBluetoothRoute.Failure { return route.localizedDescription }
        guard let native = error as? HanlinAppleBluetoothError else { return text("operationFailed") }
        let key: String = switch native {
        case .invalidRequest: "invalidRequest"
        case .unsupportedPlatform: "unsupported"
        case .missingUsageDescription: "configurationUnavailable"
        case .authorizationRequired: "authorizationRequired"
        case .authorizationDenied: "authorizationDenied"
        case .requiresForeground: "foregroundRequired"
        case .nativeIdentityNotFound: "identityNotFound"
        case .ambiguousNativeIdentity: "ambiguousIdentity"
        case .responseLimitExceeded: "responseLimit"
        }
        return text(key)
    }

    private static func text(_ key: String) -> String { RuntimeL10n.appleNative("bluetoothNative." + key) }
}
#endif
