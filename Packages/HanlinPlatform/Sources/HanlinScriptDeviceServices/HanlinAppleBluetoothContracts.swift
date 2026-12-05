import Foundation

public enum HanlinAppleBluetoothOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case requestAuthorization = "request_authorization"
    case scan
    case discover
    case readCharacteristic = "read_characteristic"
    case writeCharacteristic = "write_characteristic"
    case observeCharacteristic = "observe_characteristic"

    public var operationID: String { "bluetooth." + rawValue }

    var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .requestAuthorization: ["operation", "timeoutSeconds"]
        case .scan: ["operation", "timeoutSeconds", "serviceUUIDs", "maximumResults"]
        case .discover: ["operation", "timeoutSeconds", "peripheralID", "serviceUUIDs"]
        case .readCharacteristic:
            ["operation", "timeoutSeconds", "peripheralID", "serviceUUID", "characteristicUUID"]
        case .writeCharacteristic:
            ["operation", "timeoutSeconds", "peripheralID", "serviceUUID", "characteristicUUID", "valueBase64"]
        case .observeCharacteristic:
            ["operation", "timeoutSeconds", "peripheralID", "serviceUUID", "characteristicUUID", "maximumValues"]
        }
    }
}

/// Non-Codable host policy; callers may only tighten the published ceilings.
public struct HanlinAppleBluetoothBudget: Equatable, Sendable {
    public static let standard = Self()
    public let maximumWireBytes: Int
    public let maximumValueBytes: Int
    public let maximumAggregateValueBytes: Int
    public let maximumServiceUUIDs: Int
    public let maximumPeripherals: Int
    public let maximumCharacteristics: Int
    public let maximumValues: Int
    public let maximumTimeoutSeconds: Double
    public let cleanupWaitSeconds: Double

    private init() {
        maximumWireBytes = 262_144
        maximumValueBytes = 65_536
        maximumAggregateValueBytes = 262_144
        maximumServiceUUIDs = 16
        maximumPeripherals = 64
        maximumCharacteristics = 256
        maximumValues = 64
        maximumTimeoutSeconds = 60
        cleanupWaitSeconds = 2
    }

    public init(maximumWireBytes: Int = 262_144, maximumValueBytes: Int = 65_536,
                maximumAggregateValueBytes: Int = 262_144, maximumServiceUUIDs: Int = 16,
                maximumPeripherals: Int = 64, maximumCharacteristics: Int = 256,
                maximumValues: Int = 64, maximumTimeoutSeconds: Double = 60,
                cleanupWaitSeconds: Double = 2) throws {
        let ceiling = Self.standard
        let limits = [(maximumWireBytes, ceiling.maximumWireBytes),
                      (maximumValueBytes, ceiling.maximumValueBytes),
                      (maximumAggregateValueBytes, ceiling.maximumAggregateValueBytes),
                      (maximumServiceUUIDs, ceiling.maximumServiceUUIDs),
                      (maximumPeripherals, ceiling.maximumPeripherals),
                      (maximumCharacteristics, ceiling.maximumCharacteristics),
                      (maximumValues, ceiling.maximumValues)]
        guard limits.allSatisfy({ $0.0 > 0 && $0.0 <= $0.1 }),
              maximumValueBytes <= maximumAggregateValueBytes,
              maximumTimeoutSeconds.isFinite, maximumTimeoutSeconds > 0,
              maximumTimeoutSeconds <= ceiling.maximumTimeoutSeconds,
              cleanupWaitSeconds.isFinite, cleanupWaitSeconds > 0,
              cleanupWaitSeconds <= ceiling.cleanupWaitSeconds else {
            throw HanlinAppleBluetoothError.invalidRequest("trusted_budget")
        }
        self.maximumWireBytes = maximumWireBytes
        self.maximumValueBytes = maximumValueBytes
        self.maximumAggregateValueBytes = maximumAggregateValueBytes
        self.maximumServiceUUIDs = maximumServiceUUIDs
        self.maximumPeripherals = maximumPeripherals
        self.maximumCharacteristics = maximumCharacteristics
        self.maximumValues = maximumValues
        self.maximumTimeoutSeconds = maximumTimeoutSeconds
        self.cleanupWaitSeconds = cleanupWaitSeconds
    }
}

public struct HanlinAppleBluetoothRequest: Codable, Equatable, Sendable {
    public let operation: HanlinAppleBluetoothOperation
    public let timeoutSeconds: Double?
    public let peripheralID: String?
    public let serviceUUIDs: [String]?
    public let serviceUUID: String?
    public let characteristicUUID: String?
    public let valueBase64: String?
    public let maximumResults: Int?
    public let maximumValues: Int?

    public init(operation: HanlinAppleBluetoothOperation, timeoutSeconds: Double? = nil,
                peripheralID: String? = nil, serviceUUIDs: [String]? = nil,
                serviceUUID: String? = nil, characteristicUUID: String? = nil,
                valueBase64: String? = nil, maximumResults: Int? = nil, maximumValues: Int? = nil) {
        self.operation = operation; self.timeoutSeconds = timeoutSeconds
        self.peripheralID = peripheralID; self.serviceUUIDs = serviceUUIDs
        self.serviceUUID = serviceUUID; self.characteristicUUID = characteristicUUID
        self.valueBase64 = valueBase64; self.maximumResults = maximumResults
        self.maximumValues = maximumValues
    }

    public static func validateWireByteCount(_ json: String,
                                            budget: HanlinAppleBluetoothBudget = .standard) throws {
        guard json.utf8.count <= budget.maximumWireBytes else {
            throw HanlinAppleBluetoothError.invalidRequest("wire_byte_budget")
        }
    }

    public static func decode(_ json: String,
                              budget: HanlinAppleBluetoothBudget = .standard) throws -> Self {
        try validateWireByteCount(json, budget: budget)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinAppleBluetoothOperation(rawValue: raw),
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleBluetoothError.invalidRequest("operation_or_fields")
        }
        if let values = object["serviceUUIDs"] {
            guard let values = values as? [String], values.count <= budget.maximumServiceUUIDs else {
                throw HanlinAppleBluetoothError.invalidRequest("service_uuid_count")
            }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(budget: budget)
        return request
    }

    public func validate(budget: HanlinAppleBluetoothBudget = .standard) throws {
        var present: Set<String> = ["operation"]
        if let timeoutSeconds {
            present.insert("timeoutSeconds")
            guard timeoutSeconds.isFinite, timeoutSeconds > 0,
                  timeoutSeconds <= budget.maximumTimeoutSeconds else {
                throw HanlinAppleBluetoothError.invalidRequest("finite_timeout")
            }
        }
        if let peripheralID {
            present.insert("peripheralID")
            guard Self.isPeripheralIdentifier(peripheralID) else {
                throw HanlinAppleBluetoothError.invalidRequest("peripheral_uuid")
            }
        }
        if let serviceUUIDs {
            present.insert("serviceUUIDs")
            guard !serviceUUIDs.isEmpty, serviceUUIDs.count <= budget.maximumServiceUUIDs,
                  serviceUUIDs.allSatisfy(Self.isBluetoothUUID),
                  Set(serviceUUIDs.map { $0.uppercased() }).count == serviceUUIDs.count else {
                throw HanlinAppleBluetoothError.invalidRequest("bounded_unique_service_uuids")
            }
        }
        if let serviceUUID {
            present.insert("serviceUUID")
            guard Self.isBluetoothUUID(serviceUUID) else {
                throw HanlinAppleBluetoothError.invalidRequest("service_uuid")
            }
        }
        if let characteristicUUID {
            present.insert("characteristicUUID")
            guard Self.isBluetoothUUID(characteristicUUID) else {
                throw HanlinAppleBluetoothError.invalidRequest("characteristic_uuid")
            }
        }
        if let valueBase64 {
            present.insert("valueBase64")
            _ = try Self.canonicalBytes(valueBase64, maximum: budget.maximumValueBytes)
        }
        if let maximumResults {
            present.insert("maximumResults")
            guard (1...budget.maximumPeripherals).contains(maximumResults) else {
                throw HanlinAppleBluetoothError.invalidRequest("peripheral_limit")
            }
        }
        if let maximumValues {
            present.insert("maximumValues")
            guard (1...budget.maximumValues).contains(maximumValues) else {
                throw HanlinAppleBluetoothError.invalidRequest("value_count_limit")
            }
        }
        guard present.isSubset(of: operation.requestKeys) else {
            throw HanlinAppleBluetoothError.invalidRequest("fields_for_operation")
        }
        switch operation {
        case .capabilities, .requestAuthorization: break
        case .scan:
            guard serviceUUIDs != nil else {
                throw HanlinAppleBluetoothError.invalidRequest("explicit_scan_service_filter_required")
            }
        case .discover:
            guard peripheralID != nil, serviceUUIDs != nil else {
                throw HanlinAppleBluetoothError.invalidRequest("exact_discovery_identity_required")
            }
        case .readCharacteristic, .writeCharacteristic, .observeCharacteristic:
            guard peripheralID != nil, serviceUUID != nil, characteristicUUID != nil else {
                throw HanlinAppleBluetoothError.invalidRequest("exact_characteristic_identity_required")
            }
            if operation == .writeCharacteristic, valueBase64 == nil {
                throw HanlinAppleBluetoothError.invalidRequest("write_value_required")
            }
        }
    }

    public func encodedJSON(budget: HanlinAppleBluetoothBudget = .standard) throws -> String {
        try validate(budget: budget)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let value = String(decoding: try encoder.encode(self), as: UTF8.self)
        try Self.validateWireByteCount(value, budget: budget)
        return value
    }

    public func effectiveTimeout(budget: HanlinAppleBluetoothBudget = .standard) -> Double {
        timeoutSeconds ?? min(operation == .requestAuthorization ? 30 : 10,
                              budget.maximumTimeoutSeconds)
    }

    public static func isPeripheralIdentifier(_ text: String) -> Bool {
        text.utf8.count == 36 && isBluetoothUUID(text) && UUID(uuidString: text) != nil
    }

    /// Validate before Apple's CBUUID constructor. Native CBUUID equality, not
    /// a handwritten expansion of the Bluetooth base UUID, resolves aliases.
    public static func isBluetoothUUID(_ text: String) -> Bool {
        let bytes = text.utf8
        guard [4, 8, 36].contains(bytes.count) else { return false }
        for (index, byte) in bytes.enumerated() {
            if bytes.count == 36 && [8, 13, 18, 23].contains(index) {
                if byte != 45 { return false }
            } else if !((48...57).contains(byte) || (65...70).contains(byte) || (97...102).contains(byte)) {
                return false
            }
        }
        return true
    }

    static func canonicalBytes(_ value: String, maximum: Int) throws -> Data {
        guard value.utf8.count <= ((maximum + 2) / 3) * 4,
              let data = Data(base64Encoded: value), data.count <= maximum,
              data.base64EncodedString() == value else {
            throw HanlinAppleBluetoothError.invalidRequest("bounded_canonical_base64")
        }
        return data
    }
}

/// The original host supplies its current session/operation authority. This
/// value cannot be decoded from JSON and grants no Bluetooth permission itself.
@MainActor
public struct HanlinAppleBluetoothContext {
    public let requireCurrent: @MainActor @Sendable () throws -> Void
    public init(requireCurrent: @escaping @MainActor @Sendable () throws -> Void) {
        self.requireCurrent = requireCurrent
    }
}

public enum HanlinAppleBluetoothAuthorization: String, Codable, CaseIterable, Sendable {
    case notDetermined = "not_determined"
    case restricted, denied
    case allowedAlways = "allowed_always"
    case unavailable, unknown
}

public enum HanlinAppleBluetoothManagerState: String, Codable, CaseIterable, Sendable {
    case unknown, resetting, unsupported, unauthorized
    case poweredOff = "powered_off"
    case poweredOn = "powered_on"
}

public struct HanlinAppleBluetoothCapabilities: Codable, Equatable, Sendable {
    public let frameworkAvailable: Bool
    public let authorization: HanlinAppleBluetoothAuthorization
    public let nativeAuthorizationRawValue: Int?
    public let usageDescriptionPresent: Bool
    public let managerCreated: Bool
    public let hardwareStateObserved: Bool
    public let requiresExplicitAuthorizationRequest: Bool
    public let supportedWriteMode: String
    public let maximumOperationSeconds: Double

    public init(frameworkAvailable: Bool, authorization: HanlinAppleBluetoothAuthorization,
                nativeAuthorizationRawValue: Int?, usageDescriptionPresent: Bool) {
        self.frameworkAvailable = frameworkAvailable; self.authorization = authorization
        self.nativeAuthorizationRawValue = nativeAuthorizationRawValue
        self.usageDescriptionPresent = usageDescriptionPresent
        managerCreated = false; hardwareStateObserved = false
        requiresExplicitAuthorizationRequest = true
        supportedWriteMode = "with_response"
        maximumOperationSeconds = HanlinAppleBluetoothBudget.standard.maximumTimeoutSeconds
    }
}

public struct HanlinAppleBluetoothPeripheral: Codable, Equatable, Sendable {
    public let identifier: String
    public let name: String?
    public let advertisedLocalName: String?
    public let advertisedServiceUUIDs: [String]
    public let rssiDBm: Int?
    public let isConnectableAdvertisement: Bool?

    public init(identifier: String, name: String?, advertisedLocalName: String?,
                advertisedServiceUUIDs: [String], rssiDBm: Int?,
                isConnectableAdvertisement: Bool?) {
        self.identifier = identifier; self.name = name
        self.advertisedLocalName = advertisedLocalName
        self.advertisedServiceUUIDs = advertisedServiceUUIDs
        self.rssiDBm = rssiDBm; self.isConnectableAdvertisement = isConnectableAdvertisement
    }
}

public struct HanlinAppleBluetoothCharacteristic: Codable, Equatable, Sendable {
    public let uuid: String
    /// Decimal string preserves the original UInt bitmask across JavaScript.
    public let nativePropertiesRawValue: String
    public let properties: [String]
    public let isNotifying: Bool

    public init(uuid: String, nativePropertiesRawValue: String, properties: [String], isNotifying: Bool) {
        self.uuid = uuid; self.nativePropertiesRawValue = nativePropertiesRawValue
        self.properties = properties; self.isNotifying = isNotifying
    }
}

public struct HanlinAppleBluetoothDiscoveredService: Codable, Equatable, Sendable {
    public let uuid: String
    public let isPrimary: Bool
    public let characteristics: [HanlinAppleBluetoothCharacteristic]

    public init(uuid: String, isPrimary: Bool, characteristics: [HanlinAppleBluetoothCharacteristic]) {
        self.uuid = uuid; self.isPrimary = isPrimary; self.characteristics = characteristics
    }
}

public struct HanlinAppleBluetoothValue: Codable, Equatable, Sendable {
    public let sequence: Int
    public let receivedAt: Date
    public let valueBase64: String
    public let byteCount: Int

    public init(sequence: Int, receivedAt: Date, valueBase64: String, byteCount: Int) {
        self.sequence = sequence; self.receivedAt = receivedAt
        self.valueBase64 = valueBase64; self.byteCount = byteCount
    }
}

public enum HanlinAppleBluetoothTermination: String, Codable, CaseIterable, Sendable {
    case completed, cancelled
    case timedOut = "timed_out"
    case authorizationDenied = "authorization_denied"
    case unavailable
    case notFound = "not_found"
    case ambiguousIdentity = "ambiguous_identity"
    case unsupportedCharacteristic = "unsupported_characteristic"
    case valueTooLarge = "value_too_large"
    case responseLimitExceeded = "response_limit_exceeded"
    case nativeFailure = "native_failure"
    case invalidNativeResponse = "invalid_native_response"
    case contextInvalidated = "context_invalidated"
    case disconnected
}

public enum HanlinAppleBluetoothWriteState: String, Codable, CaseIterable, Sendable {
    case notSubmitted = "not_submitted"
    case submittedOutcomeUnknown = "submitted_outcome_unknown"
    case acknowledged
    case failedOutcomeUnknown = "failed_outcome_unknown"
}

public struct HanlinAppleBluetoothNativeError: Codable, Equatable, Sendable {
    public let domain: String
    /// NSError.code is an Int; decimal transport retains all native bits.
    public let code: String

    public init(domain: String, code: String) { self.domain = domain; self.code = code }
    public init(_ error: any Error) {
        let native = error as NSError
        domain = native.domain; code = String(native.code)
    }
}

public struct HanlinAppleBluetoothResult: Codable, Equatable, Sendable {
    public let operation: HanlinAppleBluetoothOperation
    public let termination: HanlinAppleBluetoothTermination
    public let startedAt: Date
    public let finishedAt: Date
    public let managerCreated: Bool
    public let authorization: HanlinAppleBluetoothAuthorization
    public let managerState: HanlinAppleBluetoothManagerState?
    public let peripheralID: String?
    public let connectionRequested: Bool
    public let connectionEstablished: Bool
    public let disconnectRequested: Bool
    public let disconnectObserved: Bool
    public let scanStarted: Bool
    public let scanStopped: Bool
    public let notificationEnableRequested: Bool
    public let notificationEnabled: Bool
    public let notificationDisableRequested: Bool
    public let notificationDisableObserved: Bool
    public let cleanupDeadlineExpired: Bool
    public let peripherals: [HanlinAppleBluetoothPeripheral]
    public let services: [HanlinAppleBluetoothDiscoveredService]
    public let values: [HanlinAppleBluetoothValue]
    public let writeState: HanlinAppleBluetoothWriteState
    public let writeCallbackObserved: Bool
    public let writeByteCount: Int?
    public let nativeMaximumWriteBytes: Int?
    public let nativeError: HanlinAppleBluetoothNativeError?
    public let disconnectError: HanlinAppleBluetoothNativeError?
    public let contextError: HanlinAppleBluetoothNativeError?
    public let automaticRetryAllowed: Bool

    public init(operation: HanlinAppleBluetoothOperation, termination: HanlinAppleBluetoothTermination,
                startedAt: Date, finishedAt: Date, managerCreated: Bool,
                authorization: HanlinAppleBluetoothAuthorization,
                managerState: HanlinAppleBluetoothManagerState? = nil, peripheralID: String? = nil,
                connectionRequested: Bool = false, connectionEstablished: Bool = false,
                disconnectRequested: Bool = false, disconnectObserved: Bool = false,
                scanStarted: Bool = false, scanStopped: Bool = false,
                notificationEnableRequested: Bool = false, notificationEnabled: Bool = false,
                notificationDisableRequested: Bool = false, notificationDisableObserved: Bool = false,
                cleanupDeadlineExpired: Bool = false,
                peripherals: [HanlinAppleBluetoothPeripheral] = [],
                services: [HanlinAppleBluetoothDiscoveredService] = [],
                values: [HanlinAppleBluetoothValue] = [],
                writeState: HanlinAppleBluetoothWriteState = .notSubmitted,
                writeCallbackObserved: Bool = false, writeByteCount: Int? = nil,
                nativeMaximumWriteBytes: Int? = nil, nativeError: HanlinAppleBluetoothNativeError? = nil,
                disconnectError: HanlinAppleBluetoothNativeError? = nil,
                contextError: HanlinAppleBluetoothNativeError? = nil) {
        self.operation = operation; self.termination = termination
        self.startedAt = startedAt; self.finishedAt = finishedAt; self.managerCreated = managerCreated
        self.authorization = authorization; self.managerState = managerState; self.peripheralID = peripheralID
        self.connectionRequested = connectionRequested; self.connectionEstablished = connectionEstablished
        self.disconnectRequested = disconnectRequested; self.disconnectObserved = disconnectObserved
        self.scanStarted = scanStarted; self.scanStopped = scanStopped
        self.notificationEnableRequested = notificationEnableRequested; self.notificationEnabled = notificationEnabled
        self.notificationDisableRequested = notificationDisableRequested
        self.notificationDisableObserved = notificationDisableObserved
        self.cleanupDeadlineExpired = cleanupDeadlineExpired
        self.peripherals = peripherals; self.services = services; self.values = values
        self.writeState = writeState; self.writeCallbackObserved = writeCallbackObserved
        self.writeByteCount = writeByteCount; self.nativeMaximumWriteBytes = nativeMaximumWriteBytes
        self.nativeError = nativeError; self.disconnectError = disconnectError; self.contextError = contextError
        automaticRetryAllowed = false
    }

    public func redactingReadAfterContextFailure() -> Self {
        guard contextError != nil else { return self }
        return .init(operation: operation, termination: termination, startedAt: startedAt, finishedAt: finishedAt,
                     managerCreated: managerCreated, authorization: authorization, managerState: managerState,
                     connectionRequested: connectionRequested, connectionEstablished: connectionEstablished,
                     disconnectRequested: disconnectRequested, disconnectObserved: disconnectObserved,
                     scanStarted: scanStarted, scanStopped: scanStopped,
                     notificationEnableRequested: notificationEnableRequested, notificationEnabled: notificationEnabled,
                     notificationDisableRequested: notificationDisableRequested,
                     notificationDisableObserved: notificationDisableObserved,
                     cleanupDeadlineExpired: cleanupDeadlineExpired, writeState: writeState,
                     writeCallbackObserved: writeCallbackObserved, writeByteCount: writeByteCount,
                     nativeMaximumWriteBytes: nativeMaximumWriteBytes, nativeError: nativeError,
                     disconnectError: disconnectError, contextError: contextError)
    }
}

/// The real invocation uses this value for first-cause selection and native
/// acknowledgement bookkeeping, including callbacks arriving during cleanup.
struct HanlinAppleBluetoothTerminalState: Sendable {
    private(set) var termination: HanlinAppleBluetoothTermination?
    private(set) var writeState: HanlinAppleBluetoothWriteState = .notSubmitted
    private(set) var writeCallbackObserved = false
    private(set) var nativeError: HanlinAppleBluetoothNativeError?
    private(set) var contextError: HanlinAppleBluetoothNativeError?

    mutating func select(_ cause: HanlinAppleBluetoothTermination,
                         error: HanlinAppleBluetoothNativeError? = nil) {
        if termination == nil { termination = cause }
        if nativeError == nil, let error { nativeError = error }
    }

    mutating func submittedWrite() {
        guard writeState == .notSubmitted else { return }
        writeState = .submittedOutcomeUnknown
    }

    mutating func observedWrite(error: HanlinAppleBluetoothNativeError?) {
        guard writeState == .submittedOutcomeUnknown, !writeCallbackObserved else { return }
        writeCallbackObserved = true
        writeState = error == nil ? .acknowledged : .failedOutcomeUnknown
        select(error == nil ? .completed : .nativeFailure, error: error)
    }

    mutating func contextFailed(_ error: HanlinAppleBluetoothNativeError) {
        if contextError == nil { contextError = error }
        select(.contextInvalidated)
    }
}

public enum HanlinAppleBluetoothError: Error, Equatable, Sendable {
    case invalidRequest(String)
    case unsupportedPlatform
    case missingUsageDescription
    case authorizationRequired
    case authorizationDenied
    case requiresForeground
    case nativeIdentityNotFound
    case ambiguousNativeIdentity
    case responseLimitExceeded
}
