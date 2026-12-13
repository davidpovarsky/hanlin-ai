import Foundation
#if canImport(CoreBluetooth) && (os(iOS) || os(macOS))
import CoreBluetooth
#endif
#if os(iOS) && canImport(UIKit)
import UIKit
#elseif os(macOS) && canImport(AppKit)
import AppKit
#endif

/// One native implementation, with an independently bounded native lifetime
/// for each call. Passive discovery never constructs either Bluetooth manager.
@MainActor
public enum HanlinAppleBluetoothService {
    public static func capabilities() -> HanlinAppleBluetoothCapabilities {
        #if canImport(CoreBluetooth) && (os(iOS) || os(macOS))
        let value = CBManager.authorization
        return .init(frameworkAvailable: true, authorization: authorization(value),
                     nativeAuthorizationRawValue: value.rawValue,
                     usageDescriptionPresent: usageDescriptionPresent)
        #else
        return .init(frameworkAvailable: false, authorization: .unavailable,
                     nativeAuthorizationRawValue: nil, usageDescriptionPresent: false)
        #endif
    }

    public static func execute(
        _ request: HanlinAppleBluetoothRequest,
        context: HanlinAppleBluetoothContext,
        budget: HanlinAppleBluetoothBudget = .standard
    ) async throws -> HanlinAppleBluetoothResult {
        try request.validate(budget: budget)
        guard request.operation != .capabilities else {
            throw HanlinAppleBluetoothError.invalidRequest("use_passive_capabilities")
        }
        try Task.checkCancellation()
        try context.requireCurrent()
        #if canImport(CoreBluetooth) && (os(iOS) || os(macOS))
        let available = capabilities()
        try requireAuthorizationEntry(operation: request.operation, authorization: available.authorization)
        try requireForeground(starting: true, operation: request.operation)
        guard available.usageDescriptionPresent else {
            throw HanlinAppleBluetoothError.missingUsageDescription
        }
        let services = try nativeUUIDs(request.serviceUUIDs ?? request.serviceUUID.map { [$0] } ?? [])
        let characteristic = try request.characteristicUUID.map(nativeUUID)
        let bytes = try request.valueBase64.map {
            try HanlinAppleBluetoothRequest.canonicalBytes($0, maximum: budget.maximumValueBytes)
        }
        try Task.checkCancellation()
        try context.requireCurrent()
        if request.operation == .requestAuthorization, available.authorization == .allowedAlways {
            let now = Date()
            return .init(operation: request.operation, termination: .completed, startedAt: now,
                         finishedAt: now, managerCreated: false, authorization: available.authorization)
        }
        let invocation = HanlinAppleBluetoothInvocation(
            request: request, serviceUUIDs: services, characteristicUUID: characteristic,
            writeBytes: bytes, context: context, budget: budget)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                invocation.begin(continuation)
            }
        } onCancel: {
            Task { @MainActor in invocation.cancel() }
        }
        #else
        throw HanlinAppleBluetoothError.unsupportedPlatform
        #endif
    }

    nonisolated static func requireAuthorizationEntry(
        operation: HanlinAppleBluetoothOperation,
        authorization: HanlinAppleBluetoothAuthorization
    ) throws {
        switch authorization {
        case .allowedAlways: return
        case .notDetermined:
            guard operation == .requestAuthorization else {
                throw HanlinAppleBluetoothError.authorizationRequired
            }
        case .denied, .restricted: throw HanlinAppleBluetoothError.authorizationDenied
        case .unavailable, .unknown: throw HanlinAppleBluetoothError.unsupportedPlatform
        }
    }

    #if canImport(CoreBluetooth) && (os(iOS) || os(macOS))
    static var usageDescriptionPresent: Bool {
        guard let description = Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription")
                as? String else { return false }
        return !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func authorization(_ value: CBManagerAuthorization) -> HanlinAppleBluetoothAuthorization {
        switch value {
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied: .denied
        case .allowedAlways: .allowedAlways
        @unknown default: .unknown
        }
    }

    static func managerState(_ value: CBManagerState) -> HanlinAppleBluetoothManagerState {
        switch value {
        case .unknown: .unknown
        case .resetting: .resetting
        case .unsupported: .unsupported
        case .unauthorized: .unauthorized
        case .poweredOff: .poweredOff
        case .poweredOn: .poweredOn
        @unknown default: .unknown
        }
    }

    static func requireForeground(starting: Bool,
                                  operation: HanlinAppleBluetoothOperation) throws {
        guard Bundle.main.bundleURL.pathExtension != "appex" else {
            throw HanlinAppleBluetoothError.requiresForeground
        }
        #if os(iOS) && canImport(UIKit)
        let state = UIApplication.shared.applicationState
        guard starting ? state == .active : state != .background else {
            throw HanlinAppleBluetoothError.requiresForeground
        }
        #elseif os(macOS) && canImport(AppKit)
        guard let application = NSApp,
              (starting || operation != .requestAuthorization)
                ? application.isActive : !application.isHidden else {
            throw HanlinAppleBluetoothError.requiresForeground
        }
        #else
        throw HanlinAppleBluetoothError.unsupportedPlatform
        #endif
    }

    static func nativeUUID(_ value: String) throws -> CBUUID {
        guard HanlinAppleBluetoothRequest.isBluetoothUUID(value) else {
            throw HanlinAppleBluetoothError.invalidRequest("bluetooth_uuid")
        }
        return CBUUID(string: value)
    }

    static func nativeUUIDs(_ values: [String]) throws -> [CBUUID] {
        var result: [CBUUID] = []
        for value in values {
            let uuid = try nativeUUID(value)
            guard !result.contains(uuid) else {
                throw HanlinAppleBluetoothError.invalidRequest("duplicate_native_uuid_alias")
            }
            result.append(uuid)
        }
        return result
    }

    static func selectNativeService(_ values: [CBService], uuid: CBUUID) throws -> CBService {
        let matches = values.filter { $0.uuid == uuid }
        guard !matches.isEmpty else { throw HanlinAppleBluetoothError.nativeIdentityNotFound }
        guard matches.count == 1, let selected = matches.first else {
            throw HanlinAppleBluetoothError.ambiguousNativeIdentity
        }
        return selected
    }

    static func selectNativeCharacteristic(_ values: [CBCharacteristic],
                                           uuid: CBUUID) throws -> CBCharacteristic {
        let matches = values.filter { $0.uuid == uuid }
        guard !matches.isEmpty else { throw HanlinAppleBluetoothError.nativeIdentityNotFound }
        guard matches.count == 1, let selected = matches.first else {
            throw HanlinAppleBluetoothError.ambiguousNativeIdentity
        }
        return selected
    }

    static func projectNativeService(_ value: CBService, maximumCharacteristics: Int) throws
        -> HanlinAppleBluetoothDiscoveredService {
        let values = value.characteristics ?? []
        guard values.count <= maximumCharacteristics else {
            throw HanlinAppleBluetoothError.responseLimitExceeded
        }
        return .init(uuid: value.uuid.uuidString, isPrimary: value.isPrimary,
                     characteristics: values.map(projectNativeCharacteristic))
    }

    static func projectNativeCharacteristic(_ value: CBCharacteristic) -> HanlinAppleBluetoothCharacteristic {
        let known: [(CBCharacteristicProperties, String)] = [
            (.broadcast, "broadcast"), (.read, "read"),
            (.writeWithoutResponse, "write_without_response"), (.write, "write_with_response"),
            (.notify, "notify"), (.indicate, "indicate"),
            (.authenticatedSignedWrites, "authenticated_signed_writes"),
            (.extendedProperties, "extended_properties"),
            (.notifyEncryptionRequired, "notify_encryption_required"),
            (.indicateEncryptionRequired, "indicate_encryption_required")
        ]
        return .init(uuid: value.uuid.uuidString,
                     nativePropertiesRawValue: String(value.properties.rawValue),
                     properties: known.compactMap { value.properties.contains($0.0) ? $0.1 : nil },
                     isNotifying: value.isNotifying)
    }

    static func projectNativeValue(_ value: Data, sequence: Int, receivedAt: Date,
                                   budget: HanlinAppleBluetoothBudget,
                                   remainingBytes: Int) throws -> HanlinAppleBluetoothValue {
        guard sequence >= 0, sequence < budget.maximumValues,
              value.count <= budget.maximumValueBytes, value.count <= remainingBytes else {
            throw HanlinAppleBluetoothError.responseLimitExceeded
        }
        return .init(sequence: sequence, receivedAt: receivedAt,
                     valueBase64: value.base64EncodedString(), byteCount: value.count)
    }

    static func projectAdvertisement(identifier: UUID, name: String?,
                                     advertisement: [String: Any], rssi: NSNumber,
                                     budget: HanlinAppleBluetoothBudget) throws
        -> HanlinAppleBluetoothPeripheral {
        let localName = advertisement[CBAdvertisementDataLocalNameKey] as? String
        guard [name, localName].allSatisfy({ ($0?.utf8.count ?? 0) <= 1_024 }) else {
            throw HanlinAppleBluetoothError.responseLimitExceeded
        }
        let services = advertisement[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard services.count <= budget.maximumServiceUUIDs else {
            throw HanlinAppleBluetoothError.responseLimitExceeded
        }
        let value = rssi.doubleValue
        guard value.isFinite, value.rounded(.towardZero) == value,
              value >= -128, value <= 127 else {
            throw HanlinAppleBluetoothError.invalidRequest("native_rssi")
        }
        return .init(identifier: identifier.uuidString, name: name, advertisedLocalName: localName,
                     advertisedServiceUUIDs: services.map(\.uuidString),
                     rssiDBm: value == 127 ? nil : Int(value),
                     isConnectableAdvertisement: (advertisement[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue)
    }

    static func termination(for error: any Error) -> HanlinAppleBluetoothTermination {
        switch error as? HanlinAppleBluetoothError {
        case .nativeIdentityNotFound: .notFound
        case .ambiguousNativeIdentity: .ambiguousIdentity
        case .responseLimitExceeded: .responseLimitExceeded
        default: .invalidNativeResponse
        }
    }
    #endif
}

#if canImport(CoreBluetooth) && (os(iOS) || os(macOS))
/// CoreBluetooth's central-role events use the explicit main queue. The
/// delegate conformances stay isolated; native objects never cross actors.
@MainActor
private final class HanlinAppleBluetoothInvocation: NSObject,
    @MainActor CBCentralManagerDelegate, @MainActor CBPeripheralDelegate {
    enum Phase {
        case waitingForState, scanning, connecting, discoveringServices
        case discoveringCharacteristics, reading, writing, enablingNotifications, observing
    }

    let request: HanlinAppleBluetoothRequest
    let serviceUUIDs: [CBUUID]
    let characteristicUUID: CBUUID?
    let writeBytes: Data?
    let context: HanlinAppleBluetoothContext
    let budget: HanlinAppleBluetoothBudget
    var continuation: CheckedContinuation<HanlinAppleBluetoothResult, any Error>?
    var manager: CBCentralManager?
    var peripheral: CBPeripheral?
    var selectedServices: [CBService] = []
    var characteristic: CBCharacteristic?
    var serviceIndex = 0
    var phase = Phase.waitingForState
    var terminal = HanlinAppleBluetoothTerminalState()
    var startedAt = Date()
    var managerCreated = false
    var observedState: HanlinAppleBluetoothManagerState?
    var connectionRequested = false
    var connectionEstablished = false
    var connectionFailed = false
    var disconnectRequested = false
    var disconnectObserved = false
    var scanStarted = false
    var scanStopRequested = false
    var scanStopped = false
    var notificationEnableRequested = false
    var notificationEnabled = false
    var notificationDisableRequested = false
    var notificationDisableObserved = false
    var cleanupDeadlineExpired = false
    var discovered: [HanlinAppleBluetoothPeripheral] = []
    var services: [HanlinAppleBluetoothDiscoveredService] = []
    var values: [HanlinAppleBluetoothValue] = []
    var remainingValueBytes: Int
    var writeByteCount: Int?
    var nativeMaximumWriteBytes: Int?
    var disconnectError: HanlinAppleBluetoothNativeError?
    var finishing = false
    var deadline: Task<Void, Never>?
    var cleanupDeadline: Task<Void, Never>?
    var foregroundObserver: (any NSObjectProtocol)?

    init(request: HanlinAppleBluetoothRequest, serviceUUIDs: [CBUUID],
         characteristicUUID: CBUUID?, writeBytes: Data?,
         context: HanlinAppleBluetoothContext, budget: HanlinAppleBluetoothBudget) {
        self.request = request; self.serviceUUIDs = serviceUUIDs
        self.characteristicUUID = characteristicUUID; self.writeBytes = writeBytes
        self.context = context; self.budget = budget
        remainingValueBytes = budget.maximumAggregateValueBytes
        super.init()
    }

    func begin(_ continuation: CheckedContinuation<HanlinAppleBluetoothResult, any Error>) {
        guard self.continuation == nil, !finishing else {
            continuation.resume(throwing: HanlinAppleBluetoothError.invalidRequest("invocation_already_used"))
            return
        }
        do {
            try Task.checkCancellation()
            try requireCurrent()
            try HanlinAppleBluetoothService.requireForeground(starting: true, operation: request.operation)
            try HanlinAppleBluetoothService.requireAuthorizationEntry(
                operation: request.operation, authorization: HanlinAppleBluetoothService.capabilities().authorization)
        } catch {
            continuation.resume(throwing: error); return
        }
        self.continuation = continuation
        startedAt = Date()
        #if os(iOS) && canImport(UIKit)
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.contextFailed(HanlinAppleBluetoothError.requiresForeground) }
        }
        #elseif os(macOS) && canImport(AppKit)
        if request.operation != .requestAuthorization {
            foregroundObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.contextFailed(HanlinAppleBluetoothError.requiresForeground) }
            }
        }
        #endif
        deadline = Task { @MainActor [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for: .seconds(self.request.effectiveTimeout(budget: self.budget))) }
            catch { return }
            self.deadline = nil
            self.terminate(.timedOut)
        }
        // This flag suppresses only the power alert. The entry guard above,
        // not this option, prevents an implicit first authorization request.
        manager = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
        managerCreated = true
    }

    func requireCurrent() throws {
        try context.requireCurrent()
        try HanlinAppleBluetoothService.requireForeground(starting: false, operation: request.operation)
    }

    func canContinue() -> Bool {
        guard continuation != nil, !finishing, terminal.termination == nil else { return false }
        do {
            try requireCurrent()
            if request.operation != .requestAuthorization,
               HanlinAppleBluetoothService.capabilities().authorization != .allowedAlways {
                terminal.select(.authorizationDenied)
                throw HanlinAppleBluetoothError.authorizationDenied
            }
            return true
        } catch { contextFailed(error); return false }
    }

    func cancel() { terminate(.cancelled) }

    func contextFailed(_ error: any Error) {
        guard continuation != nil, !finishing else { return }
        terminal.contextFailed(.init(error))
        requestCleanup()
    }

    func terminate(_ cause: HanlinAppleBluetoothTermination, error: (any Error)? = nil) {
        guard continuation != nil, !finishing else { return }
        terminal.select(cause, error: error.map(HanlinAppleBluetoothNativeError.init))
        requestCleanup()
    }

    func requestCleanup() {
        guard continuation != nil, !finishing, terminal.termination != nil else { return }
        if scanStarted, !scanStopRequested {
            scanStopRequested = true
            manager?.stopScan()
            scanStopped = manager?.isScanning == false
        }
        guard connectionRequested, !connectionFailed, !disconnectObserved,
              let manager, let peripheral else {
            finish(); return
        }
        if notificationEnableRequested, !notificationDisableRequested,
           peripheral.state == .connected, let characteristic {
            notificationDisableRequested = true
            peripheral.setNotifyValue(false, for: characteristic)
        }
        if !disconnectRequested {
            disconnectRequested = true
            manager.cancelPeripheralConnection(peripheral)
        }
        guard cleanupDeadline == nil else { return }
        cleanupDeadline = Task { @MainActor [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for: .seconds(self.budget.cleanupWaitSeconds)) } catch { return }
            self.cleanupDeadline = nil
            self.cleanupDeadlineExpired = true
            self.finish()
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard manager === central, continuation != nil, !finishing else { return }
        observedState = HanlinAppleBluetoothService.managerState(central.state)
        guard terminal.termination == nil else { requestCleanup(); return }
        if request.operation == .requestAuthorization {
            do { try requireCurrent() } catch { contextFailed(error); return }
            switch HanlinAppleBluetoothService.capabilities().authorization {
            case .allowedAlways: terminate(.completed)
            case .denied, .restricted: terminate(.authorizationDenied)
            default:
                if central.state == .unsupported { terminate(.unavailable) }
            }
            return
        }
        guard canContinue() else { return }
        switch central.state {
        case .poweredOn:
            guard phase == .waitingForState else { return }
            if request.operation == .scan {
                phase = .scanning; scanStarted = true
                central.scanForPeripherals(withServices: serviceUUIDs,
                                           options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            } else {
                guard let id = request.peripheralID.flatMap(UUID.init(uuidString:)) else {
                    terminate(.invalidNativeResponse); return
                }
                let matches = central.retrievePeripherals(withIdentifiers: [id])
                    .filter { $0.identifier == id }
                guard !matches.isEmpty else { terminate(.notFound); return }
                guard matches.count == 1, let selected = matches.first else {
                    terminate(.ambiguousIdentity); return
                }
                peripheral = selected; selected.delegate = self
                phase = .connecting; connectionRequested = true
                central.connect(selected, options: [CBConnectPeripheralOptionEnableAutoReconnect: false])
            }
        case .poweredOff, .unsupported: terminate(.unavailable)
        case .unauthorized: terminate(.authorizationDenied)
        case .resetting:
            if phase != .waitingForState { terminate(.unavailable) }
        case .unknown: break
        @unknown default: terminate(.unavailable)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard manager === central, phase == .scanning, canContinue() else { return }
        do {
            let value = try HanlinAppleBluetoothService.projectAdvertisement(
                identifier: peripheral.identifier, name: peripheral.name,
                advertisement: advertisementData, rssi: RSSI, budget: budget)
            if let index = discovered.firstIndex(where: { $0.identifier == value.identifier }) {
                discovered[index] = value
            } else {
                guard discovered.count < (request.maximumResults ?? min(16, budget.maximumPeripherals)) else {
                    terminate(.completed); return
                }
                discovered.append(value)
            }
            if discovered.count >= (request.maximumResults ?? min(16, budget.maximumPeripherals)) {
                terminate(.completed)
            }
        } catch { terminate(HanlinAppleBluetoothService.termination(for: error), error: error) }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard manager === central, self.peripheral === peripheral, !finishing else { return }
        connectionEstablished = true
        guard terminal.termination == nil, canContinue() else { requestCleanup(); return }
        phase = .discoveringServices
        peripheral.discoverServices(serviceUUIDs)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                        error: (any Error)?) {
        guard manager === central, self.peripheral === peripheral, !finishing else { return }
        connectionFailed = true
        terminate(.nativeFailure, error: error)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                        timestamp: CFAbsoluteTime, isReconnecting: Bool, error: (any Error)?) {
        guard manager === central, self.peripheral === peripheral, !finishing else { return }
        disconnectObserved = true
        disconnectError = error.map(HanlinAppleBluetoothNativeError.init)
        // Reconnect was explicitly disabled. Never attach a new session if the
        // system reports an unexpected reconnect attempt.
        terminal.select(isReconnecting ? .invalidNativeResponse : .disconnected,
                        error: disconnectError)
        requestCleanup()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard self.peripheral === peripheral, phase == .discoveringServices, canContinue() else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        guard let native = peripheral.services else { terminate(.invalidNativeResponse); return }
        guard native.count <= budget.maximumServiceUUIDs else { terminate(.responseLimitExceeded); return }
        do {
            selectedServices = try serviceUUIDs.map {
                try HanlinAppleBluetoothService.selectNativeService(native, uuid: $0)
            }
            serviceIndex = 0
            discoverNextCharacteristics()
        } catch { terminate(HanlinAppleBluetoothService.termination(for: error), error: error) }
    }

    func discoverNextCharacteristics() {
        guard canContinue(), let peripheral else { return }
        guard selectedServices.indices.contains(serviceIndex) else {
            terminate(.completed); return
        }
        phase = .discoveringCharacteristics
        peripheral.discoverCharacteristics(characteristicUUID.map { [$0] },
                                            for: selectedServices[serviceIndex])
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                    error: (any Error)?) {
        guard self.peripheral === peripheral, phase == .discoveringCharacteristics,
              selectedServices.indices.contains(serviceIndex),
              selectedServices[serviceIndex] === service, canContinue() else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        guard let native = service.characteristics else { terminate(.invalidNativeResponse); return }
        do {
            let remaining = budget.maximumCharacteristics - services.reduce(0) { $0 + $1.characteristics.count }
            services.append(try HanlinAppleBluetoothService.projectNativeService(
                service, maximumCharacteristics: remaining))
            if request.operation == .discover {
                serviceIndex += 1; discoverNextCharacteristics(); return
            }
            guard let characteristicUUID else { terminate(.invalidNativeResponse); return }
            let selected = try HanlinAppleBluetoothService.selectNativeCharacteristic(native, uuid: characteristicUUID)
            characteristic = selected
            guard canContinue() else { return }
            switch request.operation {
            case .readCharacteristic:
                guard selected.properties.contains(.read) else { terminate(.unsupportedCharacteristic); return }
                phase = .reading
                peripheral.readValue(for: selected)
            case .writeCharacteristic:
                guard selected.properties.contains(.write) else { terminate(.unsupportedCharacteristic); return }
                guard let writeBytes else { terminate(.invalidNativeResponse); return }
                let maximum = peripheral.maximumWriteValueLength(for: .withResponse)
                nativeMaximumWriteBytes = maximum
                guard maximum >= 0, writeBytes.count <= maximum else { terminate(.valueTooLarge); return }
                phase = .writing; writeByteCount = writeBytes.count
                terminal.submittedWrite()
                peripheral.writeValue(writeBytes, for: selected, type: .withResponse)
            case .observeCharacteristic:
                guard selected.properties.contains(.notify) || selected.properties.contains(.indicate) else {
                    terminate(.unsupportedCharacteristic); return
                }
                phase = .enablingNotifications; notificationEnableRequested = true
                peripheral.setNotifyValue(true, for: selected)
            default: terminate(.invalidNativeResponse)
            }
        } catch { terminate(HanlinAppleBluetoothService.termination(for: error), error: error) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                    error: (any Error)?) {
        guard self.peripheral === peripheral, self.characteristic === characteristic,
              request.operation == .readCharacteristic || request.operation == .observeCharacteristic,
              canContinue() else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        guard let data = characteristic.value else { terminate(.invalidNativeResponse); return }
        do {
            let value = try HanlinAppleBluetoothService.projectNativeValue(
                data, sequence: values.count, receivedAt: Date(), budget: budget,
                remainingBytes: remainingValueBytes)
            remainingValueBytes -= value.byteCount
            values.append(value)
            if characteristic.isNotifying { notificationEnabled = true }
            if request.operation == .readCharacteristic ||
                values.count >= (request.maximumValues ?? min(16, budget.maximumValues)) {
                terminate(.completed)
            }
        } catch { terminate(HanlinAppleBluetoothService.termination(for: error), error: error) }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                    error: (any Error)?) {
        guard self.peripheral === peripheral, self.characteristic === characteristic,
              continuation != nil, !finishing else { return }
        // Retain the actual .withResponse receipt after cancellation, timeout
        // or host revocation. An error still does not prove zero remote effect.
        terminal.observedWrite(error: error.map(HanlinAppleBluetoothNativeError.init))
        do { try requireCurrent() } catch { terminal.contextFailed(.init(error)) }
        requestCleanup()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: (any Error)?) {
        guard self.peripheral === peripheral, self.characteristic === characteristic,
              continuation != nil, !finishing else { return }
        if notificationDisableRequested {
            notificationDisableObserved = error == nil && !characteristic.isNotifying
            if let error { terminal.select(.nativeFailure, error: .init(error)) }
            requestCleanup()
            return
        }
        guard canContinue() else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        guard notificationEnableRequested, characteristic.isNotifying else {
            terminate(.invalidNativeResponse); return
        }
        notificationEnabled = true; phase = .observing
    }

    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard self.peripheral === peripheral, canContinue() else { return }
        if invalidatedServices.contains(where: { invalid in selectedServices.contains { $0 === invalid } }) {
            terminate(.invalidNativeResponse)
        }
    }

    func finish() {
        guard !finishing, let continuation, let cause = terminal.termination else { return }
        finishing = true; self.continuation = nil
        if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }
        foregroundObserver = nil
        let deadline = self.deadline, cleanupDeadline = self.cleanupDeadline
        self.deadline = nil; self.cleanupDeadline = nil
        deadline?.cancel(); cleanupDeadline?.cancel()
        if scanStarted, !scanStopped { scanStopped = manager?.isScanning == false }
        let id = peripheral?.identifier.uuidString
        peripheral?.delegate = nil; manager?.delegate = nil
        peripheral = nil; manager = nil; characteristic = nil; selectedServices = []
        Task { @MainActor in
            await deadline?.value
            await cleanupDeadline?.value
            do { try self.requireCurrent() } catch { self.terminal.contextFailed(.init(error)) }
            let authorization = HanlinAppleBluetoothService.capabilities().authorization
            if self.request.operation != .requestAuthorization, authorization != .allowedAlways {
                self.terminal.contextFailed(.init(HanlinAppleBluetoothError.authorizationDenied))
            }
            let result = HanlinAppleBluetoothResult(
                operation: self.request.operation, termination: cause,
                startedAt: self.startedAt, finishedAt: Date(),
                managerCreated: self.managerCreated, authorization: authorization,
                managerState: self.observedState, peripheralID: id,
                connectionRequested: self.connectionRequested, connectionEstablished: self.connectionEstablished,
                disconnectRequested: self.disconnectRequested, disconnectObserved: self.disconnectObserved,
                scanStarted: self.scanStarted, scanStopped: self.scanStopped,
                notificationEnableRequested: self.notificationEnableRequested,
                notificationEnabled: self.notificationEnabled,
                notificationDisableRequested: self.notificationDisableRequested,
                notificationDisableObserved: self.notificationDisableObserved,
                cleanupDeadlineExpired: self.cleanupDeadlineExpired,
                peripherals: self.discovered, services: self.services, values: self.values,
                writeState: self.terminal.writeState,
                writeCallbackObserved: self.terminal.writeCallbackObserved,
                writeByteCount: self.writeByteCount, nativeMaximumWriteBytes: self.nativeMaximumWriteBytes,
                nativeError: self.terminal.nativeError, disconnectError: self.disconnectError,
                contextError: self.terminal.contextError)
            continuation.resume(returning: result.redactingReadAfterContextFailure())
        }
    }
}
#endif
