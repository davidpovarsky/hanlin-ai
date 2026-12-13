import Foundation
#if os(iOS) && canImport(UIKit)
import UIKit
#endif

public enum HanlinAppleAccessorySetupOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, accessories
    case showPicker = "show_picker"
    case renameAccessory = "rename_accessory"
    case removeAccessory = "remove_accessory"

    public var operationID: String { "accessory_setup." + rawValue }
    var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .accessories: ["operation", "timeoutSeconds"]
        case .showPicker: ["operation", "profileIDs", "timeoutSeconds"]
        case .renameAccessory, .removeAccessory: ["operation", "accessoryID", "timeoutSeconds"]
        }
    }
}

/// A trusted, configurable work policy. It cannot be decoded from a request.
public struct HanlinAppleAccessorySetupBudget: Equatable, Sendable {
    public static let standard = Self()
    public let maximumWireBytes: Int
    public let maximumTextBytes: Int
    public let maximumTotalTextBytes: Int
    public let maximumProfiles: Int
    public let maximumAccessories: Int
    public let maximumEvents: Int
    public let maximumTimeoutSeconds: Double
    public let cleanupTimeoutSeconds: Double

    public init(maximumWireBytes: Int = 1_048_576, maximumTextBytes: Int = 65_536,
                maximumTotalTextBytes: Int = 1_048_576, maximumProfiles: Int = 256,
                maximumAccessories: Int = 4_096, maximumEvents: Int = 4_096,
                maximumTimeoutSeconds: Double = 300, cleanupTimeoutSeconds: Double = 2) {
        self.maximumWireBytes = maximumWireBytes; self.maximumTextBytes = maximumTextBytes
        self.maximumTotalTextBytes = maximumTotalTextBytes; self.maximumProfiles = maximumProfiles
        self.maximumAccessories = maximumAccessories; self.maximumEvents = maximumEvents
        self.maximumTimeoutSeconds = maximumTimeoutSeconds; self.cleanupTimeoutSeconds = cleanupTimeoutSeconds
    }

    public func validate() throws {
        guard [maximumWireBytes, maximumTextBytes, maximumTotalTextBytes, maximumProfiles,
               maximumAccessories, maximumEvents].allSatisfy({ $0 > 0 }),
              maximumTimeoutSeconds.isFinite, maximumTimeoutSeconds > 0,
              cleanupTimeoutSeconds.isFinite, cleanupTimeoutSeconds > 0,
              maximumTimeoutSeconds <= Self.maximumSleepSeconds,
              cleanupTimeoutSeconds <= Self.maximumSleepSeconds else {
            throw HanlinAppleAccessorySetupError.invalidRequest("invalid_trusted_budget")
        }
    }
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumWireBytes else {
            throw HanlinAppleAccessorySetupError.invalidRequest("request_wire_bytes")
        }
    }
    static var maximumSleepSeconds: Double { Double(UInt64.max / 1_000_000_000) }
    func consume(_ text: String, remaining: inout Int) throws {
        let count = text.utf8.count
        guard count <= maximumTextBytes, count <= remaining else {
            throw HanlinAppleAccessorySetupError.invalidRequest("text_bytes")
        }
        remaining -= count
    }
    func nanoseconds(_ seconds: Double) -> UInt64 {
        // Callers validate finite, positive values against maximumSleepSeconds.
        UInt64(seconds * 1_000_000_000)
    }
}

public struct HanlinAppleAccessorySetupRequest: Codable, Equatable, Sendable {
    public let operation: HanlinAppleAccessorySetupOperation
    public let profileIDs: [String]?
    public let accessoryID: String?
    public let timeoutSeconds: Double?

    public init(operation: HanlinAppleAccessorySetupOperation, profileIDs: [String]? = nil,
                accessoryID: String? = nil, timeoutSeconds: Double? = nil) {
        self.operation = operation; self.profileIDs = profileIDs
        self.accessoryID = accessoryID; self.timeoutSeconds = timeoutSeconds
    }

    public static func decode(_ json: String,
                              budget: HanlinAppleAccessorySetupBudget = .standard) throws -> Self {
        try budget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let object: [String: Any]
        do {
            guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw HanlinAppleAccessorySetupError.invalidRequest("object_required")
            }
            object = value
        } catch let error as HanlinAppleAccessorySetupError { throw error }
        catch { throw HanlinAppleAccessorySetupError.invalidRequest("malformed_json") }
        guard let name = object["operation"] as? String,
              let operation = HanlinAppleAccessorySetupOperation(rawValue: name),
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleAccessorySetupError.invalidRequest("operation_or_fields")
        }
        if let raw = object["profileIDs"] {
            guard let array = raw as? NSArray, array.count > 0, array.count <= budget.maximumProfiles else {
                throw HanlinAppleAccessorySetupError.invalidRequest("profileIDs")
            }
            var remaining = budget.maximumTotalTextBytes
            for element in array {
                guard let value = element as? String else {
                    throw HanlinAppleAccessorySetupError.invalidRequest("profileIDs")
                }
                try budget.consume(value, remaining: &remaining)
            }
        }
        let value: Self
        do { value = try JSONDecoder().decode(Self.self, from: data) }
        catch { throw HanlinAppleAccessorySetupError.invalidRequest("field_types") }
        try value.validate(budget: budget)
        return value
    }

    public func validate(budget: HanlinAppleAccessorySetupBudget = .standard) throws {
        _ = try admittedData(budget: budget)
    }

    public func encodedJSON(budget: HanlinAppleAccessorySetupBudget = .standard) throws -> String {
        String(decoding: try admittedData(budget: budget), as: UTF8.self)
    }

    private func admittedData(budget: HanlinAppleAccessorySetupBudget) throws -> Data {
        try budget.validate()
        var fields: Set<String> = ["operation"]
        if profileIDs != nil { fields.insert("profileIDs") }
        if accessoryID != nil { fields.insert("accessoryID") }
        if timeoutSeconds != nil { fields.insert("timeoutSeconds") }
        guard fields.isSubset(of: operation.requestKeys) else {
            throw HanlinAppleAccessorySetupError.invalidRequest("operation_or_fields")
        }
        if let timeoutSeconds {
            guard timeoutSeconds.isFinite, timeoutSeconds > 0,
                  timeoutSeconds <= budget.maximumTimeoutSeconds else {
                throw HanlinAppleAccessorySetupError.invalidRequest("timeoutSeconds")
            }
        }
        var remaining = budget.maximumTotalTextBytes
        if let profileIDs {
            guard !profileIDs.isEmpty, profileIDs.count <= budget.maximumProfiles else {
                throw HanlinAppleAccessorySetupError.invalidRequest("profileIDs")
            }
            for id in profileIDs {
                try budget.consume(id, remaining: &remaining)
                guard Self.isLogicalID(id) else {
                    throw HanlinAppleAccessorySetupError.invalidRequest("profileID")
                }
            }
            guard Set(profileIDs).count == profileIDs.count else {
                throw HanlinAppleAccessorySetupError.invalidRequest("duplicate_profileID")
            }
        }
        if let accessoryID {
            try budget.consume(accessoryID, remaining: &remaining)
            guard Self.isAccessoryID(accessoryID) else {
                throw HanlinAppleAccessorySetupError.invalidRequest("accessoryID")
            }
        }
        switch operation {
        case .showPicker:
            guard profileIDs != nil else { throw HanlinAppleAccessorySetupError.invalidRequest("profileIDs") }
        case .renameAccessory, .removeAccessory:
            guard accessoryID != nil else { throw HanlinAppleAccessorySetupError.invalidRequest("accessoryID") }
        case .capabilities, .accessories: break
        }
        // The typed entry checks collections and strings before the encoder allocates.
        let data = try JSONEncoder().encode(self)
        try budget.validateWireByteCount(data.count)
        return data
    }

    func effectiveTimeout(budget: HanlinAppleAccessorySetupBudget) -> Double {
        timeoutSeconds ?? min(120, budget.maximumTimeoutSeconds)
    }
    static func isLogicalID(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
                || $0 == 45 || $0 == 46 || $0 == 95
        }
    }
    static func isAccessoryID(_ value: String) -> Bool {
        guard value.utf8.count == 36, let id = UUID(uuidString: value) else { return false }
        return id.uuidString.lowercased() == value.lowercased()
    }
}

/// Immutable, trusted product identity. A model cannot submit or decode it.
public struct HanlinAppleAccessorySetupProfileIdentity: Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let bluetoothServiceUUID: String
    public let bluetoothNameSubstring: String
    public let bluetoothCompanyIdentifier: UInt16?
    public let supportsLEPairing: Bool

    public init(id: String, displayName: String, bluetoothServiceUUID: String,
                bluetoothNameSubstring: String, bluetoothCompanyIdentifier: UInt16? = nil,
                supportsLEPairing: Bool = false) {
        self.id = id; self.displayName = displayName; self.bluetoothServiceUUID = bluetoothServiceUUID
        self.bluetoothNameSubstring = bluetoothNameSubstring
        self.bluetoothCompanyIdentifier = bluetoothCompanyIdentifier; self.supportsLEPairing = supportsLEPairing
    }
    func validate(budget: HanlinAppleAccessorySetupBudget, remaining: inout Int) throws {
        for value in [id, displayName, bluetoothServiceUUID, bluetoothNameSubstring] {
            try budget.consume(value, remaining: &remaining)
        }
        guard HanlinAppleAccessorySetupRequest.isLogicalID(id),
              !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !bluetoothNameSubstring.isEmpty,
              [4, 36].contains(bluetoothServiceUUID.utf8.count),
              HanlinAppleBluetoothRequest.isBluetoothUUID(bluetoothServiceUUID) else {
            throw HanlinAppleAccessorySetupError.invalidConfiguration("profile_identity")
        }
    }
}

/// Product images are original native assets, supplied by the trusted host only.
@MainActor
public struct HanlinAppleAccessorySetupProfile {
    public let identity: HanlinAppleAccessorySetupProfileIdentity
    #if os(iOS) && canImport(UIKit)
    public let productImage: UIImage
    public init(identity: HanlinAppleAccessorySetupProfileIdentity, productImage: UIImage) {
        self.identity = identity; self.productImage = productImage
    }
    #endif
}

/// No default product list, JSON decoder or discovery-profile registry.
@MainActor
public struct HanlinAppleAccessorySetupConfiguration {
    public let profiles: [HanlinAppleAccessorySetupProfile]
    public init(profiles: [HanlinAppleAccessorySetupProfile]) { self.profiles = profiles }
}

public struct HanlinAppleAccessorySetupProfileSummary: Codable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public init(id: String, displayName: String) { self.id = id; self.displayName = displayName }
}

public struct HanlinAppleAccessorySetupCapabilities: Codable, Equatable, Sendable {
    public let platformSupported: Bool
    public let minimumIOSVersion: String
    public let configurationProvided: Bool
    public let configuredProfileCount: Int
    public let configuredProfiles: [HanlinAppleAccessorySetupProfileSummary]
    public let configurationValid: Bool
    public let configurationIssues: [String]
    public let configuredOperations: [HanlinAppleAccessorySetupOperation]
    public let nativeSessionCreated: Bool
    public let hardwareSupportObserved: Bool
    public let requiresPhysicalDevice: Bool
    public let requiresCurrentUISession: Bool

    public init(platformSupported: Bool, configurationProvided: Bool, configuredProfileCount: Int,
                configurationValid: Bool, configurationIssues: [String],
                configuredOperations: [HanlinAppleAccessorySetupOperation],
                configuredProfiles: [HanlinAppleAccessorySetupProfileSummary] = []) {
        self.platformSupported = platformSupported; minimumIOSVersion = "18.0"
        self.configurationProvided = configurationProvided; self.configuredProfileCount = configuredProfileCount
        self.configurationValid = configurationValid; self.configurationIssues = configurationIssues
        self.configuredProfiles = configuredProfiles
        self.configuredOperations = configuredOperations
        nativeSessionCreated = false; hardwareSupportObserved = false
        requiresPhysicalDevice = true; requiresCurrentUISession = true
    }
}

public enum HanlinAppleAccessorySetupAuthorizationState: String, Codable, CaseIterable, Sendable {
    case unauthorized, awaitingAuthorization = "awaiting_authorization", authorized, unknown
}
public struct HanlinAppleAccessorySetupAccessory: Codable, Equatable, Sendable {
    public let bluetoothIdentifier: String
    public let displayName: String
    public let authorization: HanlinAppleAccessorySetupAuthorizationState
    public let nativeStateRawValue: String
    public init(bluetoothIdentifier: String, displayName: String,
                authorization: HanlinAppleAccessorySetupAuthorizationState, nativeStateRawValue: String) {
        self.bluetoothIdentifier = bluetoothIdentifier; self.displayName = displayName
        self.authorization = authorization; self.nativeStateRawValue = nativeStateRawValue
    }
}
public enum HanlinAppleAccessorySetupEventKind: String, Codable, CaseIterable, Sendable {
    case activated, invalidated
    case accessoryAdded = "accessory_added", accessoryChanged = "accessory_changed", accessoryRemoved = "accessory_removed"
    case pickerPresented = "picker_presented", pickerDismissed = "picker_dismissed"
    case setupFailed = "setup_failed", pairing, rename, other
}
public struct HanlinAppleAccessorySetupEvent: Codable, Equatable, Sendable {
    public let kind: HanlinAppleAccessorySetupEventKind
    public let nativeTypeRawValue: String
    public let receivedAt: Date
    public let accessory: HanlinAppleAccessorySetupAccessory?
    public let nativeError: HanlinAppleBluetoothNativeError?
    public init(kind: HanlinAppleAccessorySetupEventKind, nativeTypeRawValue: String, receivedAt: Date,
                accessory: HanlinAppleAccessorySetupAccessory? = nil, nativeError: HanlinAppleBluetoothNativeError? = nil) {
        self.kind = kind; self.nativeTypeRawValue = nativeTypeRawValue; self.receivedAt = receivedAt
        self.accessory = accessory; self.nativeError = nativeError
    }
}
public enum HanlinAppleAccessorySetupTermination: String, Codable, CaseIterable, Sendable {
    case completed, cancelled, timedOut = "timed_out", contextInvalidated = "context_invalidated"
    case nativeInvalidated = "native_invalidated", failed, responseLimitExceeded = "response_limit_exceeded"
}
public enum HanlinAppleAccessorySetupEffectState: String, Codable, CaseIterable, Sendable {
    case notSubmitted = "not_submitted", submittedOutcomeUnknown = "submitted_outcome_unknown"
    case nativeAcknowledged = "native_acknowledged", failedOutcomeUnknown = "failed_outcome_unknown"
}

/// Native acknowledgements describe API completion, never a successful GATT
/// connection, physical-device processing or delivery beyond the reported event.
public struct HanlinAppleAccessorySetupResult: Codable, Equatable, Sendable {
    public let operation: HanlinAppleAccessorySetupOperation
    public let termination: HanlinAppleAccessorySetupTermination
    public let startedAt: Date
    public let finishedAt: Date
    public let sessionCreated: Bool
    public let activationObserved: Bool
    public let actionSubmitted: Bool
    public let completionObserved: Bool
    public let completionSucceeded: Bool?
    public let effectState: HanlinAppleAccessorySetupEffectState
    public let pickerPresented: Bool
    public let pickerDismissed: Bool
    public let invalidationRequested: Bool
    public let invalidationObserved: Bool
    public let cleanupDeadlineExpired: Bool
    public let responseLimitExceeded: Bool
    public let accessoryAddedObserved: Bool
    public let accessoryChangedObserved: Bool
    public let accessoryRemovedObserved: Bool
    public let targetAccessoryID: String?
    public let accessories: [HanlinAppleAccessorySetupAccessory]
    public let events: [HanlinAppleAccessorySetupEvent]
    public let nativeError: HanlinAppleBluetoothNativeError?
    public let completionError: HanlinAppleBluetoothNativeError?
    public let contextError: HanlinAppleBluetoothNativeError?
    public let automaticRetryAllowed: Bool

    public init(operation: HanlinAppleAccessorySetupOperation, termination: HanlinAppleAccessorySetupTermination,
                startedAt: Date, finishedAt: Date, sessionCreated: Bool, activationObserved: Bool,
                actionSubmitted: Bool = false, completionObserved: Bool = false,
                pickerPresented: Bool = false, pickerDismissed: Bool = false,
                invalidationRequested: Bool = false, invalidationObserved: Bool = false,
                cleanupDeadlineExpired: Bool = false, responseLimitExceeded: Bool = false,
                accessoryAddedObserved: Bool = false,
                accessoryChangedObserved: Bool = false, accessoryRemovedObserved: Bool = false,
                targetAccessoryID: String? = nil, accessories: [HanlinAppleAccessorySetupAccessory] = [],
                events: [HanlinAppleAccessorySetupEvent] = [], nativeError: HanlinAppleBluetoothNativeError? = nil,
                completionError: HanlinAppleBluetoothNativeError? = nil,
                contextError: HanlinAppleBluetoothNativeError? = nil) {
        self.operation = operation; self.termination = termination
        self.startedAt = startedAt; self.finishedAt = finishedAt
        self.sessionCreated = sessionCreated; self.activationObserved = activationObserved
        self.actionSubmitted = actionSubmitted; self.completionObserved = completionObserved
        completionSucceeded = completionObserved ? completionError == nil : nil
        effectState = !actionSubmitted ? .notSubmitted : !completionObserved ? .submittedOutcomeUnknown
            : completionError == nil ? .nativeAcknowledged : .failedOutcomeUnknown
        self.pickerPresented = pickerPresented; self.pickerDismissed = pickerDismissed
        self.invalidationRequested = invalidationRequested; self.invalidationObserved = invalidationObserved
        self.cleanupDeadlineExpired = cleanupDeadlineExpired
        self.responseLimitExceeded = responseLimitExceeded
        self.accessoryAddedObserved = accessoryAddedObserved; self.accessoryChangedObserved = accessoryChangedObserved
        self.accessoryRemovedObserved = accessoryRemovedObserved
        self.targetAccessoryID = targetAccessoryID; self.accessories = accessories; self.events = events
        self.nativeError = nativeError; self.completionError = completionError; self.contextError = contextError
        automaticRetryAllowed = false
    }

    public func redactingForContextFailure(_ error: any Error) -> Self {
        .init(operation: operation, termination: termination, startedAt: startedAt, finishedAt: finishedAt,
              sessionCreated: sessionCreated, activationObserved: activationObserved,
              actionSubmitted: actionSubmitted, completionObserved: completionObserved,
              pickerPresented: pickerPresented, pickerDismissed: pickerDismissed,
              invalidationRequested: invalidationRequested, invalidationObserved: invalidationObserved,
              cleanupDeadlineExpired: cleanupDeadlineExpired, responseLimitExceeded: responseLimitExceeded,
              accessoryAddedObserved: accessoryAddedObserved,
              accessoryChangedObserved: accessoryChangedObserved, accessoryRemovedObserved: accessoryRemovedObserved,
              nativeError: nativeError, completionError: completionError,
              contextError: contextError ?? HanlinAppleBluetoothNativeError(error))
    }
}

public enum HanlinAppleAccessorySetupError: Error, Equatable, Sendable {
    case invalidRequest(String), invalidConfiguration(String), unsupportedPlatform, requiresForeground
    case nativeIdentityNotFound, ambiguousNativeIdentity, responseLimitExceeded
}
