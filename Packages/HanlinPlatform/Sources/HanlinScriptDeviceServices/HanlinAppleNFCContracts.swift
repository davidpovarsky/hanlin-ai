import Foundation

public enum HanlinAppleNFCOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case readNDEF = "read_ndef"
    case writeNDEF = "write_ndef"

    public var operationID: String { "nfc." + rawValue }
    var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .readNDEF: ["operation", "timeoutSeconds", "alertMessage"]
        case .writeNDEF: ["operation", "timeoutSeconds", "alertMessage", "message"]
        }
    }
}

/// Trusted Swift-only policy. JSON cannot enlarge the original native limits.
public struct HanlinAppleNFCBudget: Equatable, Sendable {
    public static let standard = Self()
    public let maximumWireBytes: Int
    public let maximumMessageBytes: Int
    public let maximumRecords: Int
    public let maximumTimeoutSeconds: Double
    public let invalidationWaitSeconds: Double

    private init() {
        maximumWireBytes = 262_144
        maximumMessageBytes = 131_072
        maximumRecords = 64
        maximumTimeoutSeconds = 60
        invalidationWaitSeconds = 2
    }

    public init(maximumWireBytes: Int = 262_144, maximumMessageBytes: Int = 131_072,
                maximumRecords: Int = 64, maximumTimeoutSeconds: Double = 60,
                invalidationWaitSeconds: Double = 2) throws {
        let ceiling = Self.standard
        guard (1...ceiling.maximumWireBytes).contains(maximumWireBytes),
              (1...ceiling.maximumMessageBytes).contains(maximumMessageBytes),
              (1...ceiling.maximumRecords).contains(maximumRecords),
              maximumTimeoutSeconds.isFinite, maximumTimeoutSeconds > 0,
              maximumTimeoutSeconds <= ceiling.maximumTimeoutSeconds,
              invalidationWaitSeconds.isFinite, invalidationWaitSeconds > 0,
              invalidationWaitSeconds <= ceiling.invalidationWaitSeconds else {
            throw HanlinAppleNFCError.invalidRequest("trusted_budget")
        }
        self.maximumWireBytes = maximumWireBytes
        self.maximumMessageBytes = maximumMessageBytes
        self.maximumRecords = maximumRecords
        self.maximumTimeoutSeconds = maximumTimeoutSeconds
        self.invalidationWaitSeconds = invalidationWaitSeconds
    }
}

/// Exact NDEF fields, without interpreting a tag as a command or URL to open.
/// Type/identifier are limited by the native one-octet NDEF field lengths.
public struct HanlinAppleNFCRecord: Codable, Equatable, Sendable {
    public let typeNameFormat: UInt8
    public let typeBase64: String
    public let identifierBase64: String
    public let payloadBase64: String

    public init(typeNameFormat: UInt8, typeBase64: String, identifierBase64: String,
                payloadBase64: String) {
        self.typeNameFormat = typeNameFormat
        self.typeBase64 = typeBase64
        self.identifierBase64 = identifierBase64
        self.payloadBase64 = payloadBase64
    }

    func decodedFields(budget: HanlinAppleNFCBudget, writing: Bool) throws
        -> (type: Data, identifier: Data, payload: Data) {
        guard typeNameFormat <= 6, !writing || typeNameFormat != 6 else {
            throw HanlinAppleNFCError.invalidRequest("type_name_format")
        }
        let type = try Self.canonicalBytes(typeBase64, maximum: 255)
        let identifier = try Self.canonicalBytes(identifierBase64, maximum: 255)
        let payload = try Self.canonicalBytes(payloadBase64, maximum: budget.maximumMessageBytes)
        if writing {
            switch typeNameFormat {
            case 0:
                guard type.isEmpty, identifier.isEmpty, payload.isEmpty else {
                    throw HanlinAppleNFCError.invalidRequest("empty_record_fields")
                }
            case 1...4:
                guard !type.isEmpty else {
                    throw HanlinAppleNFCError.invalidRequest("record_type_required")
                }
            case 5:
                guard type.isEmpty else {
                    throw HanlinAppleNFCError.invalidRequest("unknown_record_has_type")
                }
            default: throw HanlinAppleNFCError.invalidRequest("chunk_continuation_not_writable")
            }
        }
        return (type, identifier, payload)
    }

    static func canonicalBytes(_ value: String, maximum: Int) throws -> Data {
        let maximumEncoded = ((maximum + 2) / 3) * 4
        guard value.utf8.count <= maximumEncoded,
              let data = Data(base64Encoded: value),
              data.count <= maximum, data.base64EncodedString() == value else {
            throw HanlinAppleNFCError.invalidRequest("bounded_canonical_base64")
        }
        return data
    }
}

public struct HanlinAppleNFCMessage: Codable, Equatable, Sendable {
    public let records: [HanlinAppleNFCRecord]
    public init(records: [HanlinAppleNFCRecord]) { self.records = records }

    public func validate(budget: HanlinAppleNFCBudget = .standard, writing: Bool = true) throws {
        guard records.count <= budget.maximumRecords, !writing || !records.isEmpty else {
            throw HanlinAppleNFCError.invalidRequest("record_count")
        }
        var remaining = budget.maximumMessageBytes
        for record in records {
            let fields = try record.decodedFields(budget: budget, writing: writing)
            for count in [fields.type.count, fields.identifier.count, fields.payload.count] {
                guard count <= remaining else {
                    throw HanlinAppleNFCError.invalidRequest("message_byte_budget")
                }
                remaining -= count
            }
        }
        // The original native NFCNDEFMessage.length additionally accounts for
        // record headers before any tag write. This is not an NDEF encoder.
    }
}

public struct HanlinAppleNFCRequest: Codable, Equatable, Sendable {
    public let operation: HanlinAppleNFCOperation
    public let timeoutSeconds: Double?
    public let alertMessage: String?
    public let message: HanlinAppleNFCMessage?

    public init(operation: HanlinAppleNFCOperation, timeoutSeconds: Double? = nil,
                alertMessage: String? = nil, message: HanlinAppleNFCMessage? = nil) {
        self.operation = operation
        self.timeoutSeconds = timeoutSeconds
        self.alertMessage = alertMessage
        self.message = message
    }

    public static func validateWireByteCount(_ json: String,
                                            budget: HanlinAppleNFCBudget = .standard) throws {
        guard json.utf8.count <= budget.maximumWireBytes else {
            throw HanlinAppleNFCError.invalidRequest("wire_byte_budget")
        }
    }

    public static func decode(_ json: String, budget: HanlinAppleNFCBudget = .standard) throws -> Self {
        try validateWireByteCount(json, budget: budget)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinAppleNFCOperation(rawValue: raw),
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleNFCError.invalidRequest("operation_or_fields")
        }
        if let value = object["message"] {
            guard let message = value as? [String: Any], Set(message.keys) == ["records"],
                  let records = message["records"] as? [[String: Any]],
                  records.count <= budget.maximumRecords else {
                throw HanlinAppleNFCError.invalidRequest("message_fields")
            }
            let fields: Set<String> = ["typeNameFormat", "typeBase64", "identifierBase64", "payloadBase64"]
            guard records.allSatisfy({ Set($0.keys) == fields &&
                !$0.values.contains(where: { $0 is NSNull }) }) else {
                throw HanlinAppleNFCError.invalidRequest("record_fields")
            }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(budget: budget)
        return request
    }

    public func validate(budget: HanlinAppleNFCBudget = .standard) throws {
        if let timeoutSeconds {
            guard timeoutSeconds.isFinite, timeoutSeconds > 0,
                  timeoutSeconds <= budget.maximumTimeoutSeconds else {
                throw HanlinAppleNFCError.invalidRequest("finite_session_timeout")
            }
        }
        if let alertMessage {
            guard !alertMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  alertMessage.utf8.count <= 256,
                  !alertMessage.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
                throw HanlinAppleNFCError.invalidRequest("alert_message")
            }
        }
        switch operation {
        case .capabilities:
            guard timeoutSeconds == nil, alertMessage == nil, message == nil else {
                throw HanlinAppleNFCError.invalidRequest("passive_operation_fields")
            }
        case .readNDEF:
            guard message == nil else { throw HanlinAppleNFCError.invalidRequest("read_has_write_message") }
        case .writeNDEF:
            guard let message else { throw HanlinAppleNFCError.invalidRequest("write_message_required") }
            try message.validate(budget: budget, writing: true)
        }
    }

    public func encodedJSON(budget: HanlinAppleNFCBudget = .standard) throws -> String {
        try validate(budget: budget)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let value = String(decoding: try encoder.encode(self), as: UTF8.self)
        try Self.validateWireByteCount(value, budget: budget)
        return value
    }

    public func effectiveTimeout(budget: HanlinAppleNFCBudget = .standard) -> Double {
        timeoutSeconds ?? min(30, budget.maximumTimeoutSeconds)
    }
}

/// An admitted original host supplies this Swift-only closure from its current
/// visible session after the user's explicit Scan/Write action. It is neither a
/// JSON grant nor a replacement for the host's capability/operation policy.
@MainActor
public struct HanlinAppleNFCPresentation {
    public let requireCurrent: @MainActor @Sendable () throws -> Void
    public init(requireCurrent: @escaping @MainActor @Sendable () throws -> Void) {
        self.requireCurrent = requireCurrent
    }
}

public struct HanlinAppleNFCCapabilities: Codable, Equatable, Sendable {
    public let platformSupported: Bool
    public let readingAvailable: Bool
    public let usageDescriptionPresent: Bool
    public let requiredEntitlement: String
    public let requiredEntitlementFormat: String
    public let entitlementVerified: Bool
    public let requiresVisibleUserPresentation: Bool
    public let maximumNativeSessionSeconds: Int

    public init(platformSupported: Bool, readingAvailable: Bool, usageDescriptionPresent: Bool) {
        self.platformSupported = platformSupported
        self.readingAvailable = readingAvailable
        self.usageDescriptionPresent = usageDescriptionPresent
        requiredEntitlement = "com.apple.developer.nfc.readersession.formats"
        requiredEntitlementFormat = "NDEF"
        entitlementVerified = false
        requiresVisibleUserPresentation = true
        maximumNativeSessionSeconds = 60
    }
}

public enum HanlinAppleNFCTermination: String, Codable, CaseIterable, Sendable {
    case completed, cancelled
    case timedOut = "timed_out"
    case contextInvalidated = "context_invalidated"
    case nativeFailure = "native_failure"
    case ambiguousTags = "ambiguous_tags"
    case tagUnavailable = "tag_unavailable"
    case unsupportedTag = "unsupported_tag"
    case readOnly = "read_only"
    case messageTooLarge = "message_too_large"
    case invalidNativeResponse = "invalid_native_response"
}

public enum HanlinAppleNFCWriteState: String, Codable, CaseIterable, Sendable {
    case notSubmitted = "not_submitted"
    case submittedOutcomeUnknown = "submitted_outcome_unknown"
    case succeeded
    /// A native error confirms failure of the request, not an unchanged tag.
    case failedOutcomeUnknown = "failed_outcome_unknown"
}

public struct HanlinAppleNFCNativeError: Codable, Equatable, Sendable {
    public let domain: String
    public let code: Int
    public init(domain: String, code: Int) { self.domain = domain; self.code = code }
    init(_ error: any Error) {
        let value = error as NSError
        domain = value.domain; code = value.code
    }
}

public struct HanlinAppleNFCResult: Codable, Equatable, Sendable {
    public let operation: HanlinAppleNFCOperation
    public let termination: HanlinAppleNFCTermination
    public let startedAt: Date
    public let finishedAt: Date
    public let sessionBegan: Bool
    public let sessionBecameActive: Bool
    public let nativeInvalidationObserved: Bool
    public let writeState: HanlinAppleNFCWriteState
    public let writeCallbackObserved: Bool
    public let nativeStatusRawValue: UInt?
    public let capacityBytes: Int?
    public let tagAvailable: Bool?
    public let message: HanlinAppleNFCMessage?
    public let nativeMessageLength: Int?
    public let nativeError: HanlinAppleNFCNativeError?
    public let nativeInvalidationError: HanlinAppleNFCNativeError?
    public let contextError: HanlinAppleNFCNativeError?
    public let automaticRetryAllowed: Bool

    public init(operation: HanlinAppleNFCOperation, termination: HanlinAppleNFCTermination,
                startedAt: Date, finishedAt: Date, sessionBegan: Bool,
                sessionBecameActive: Bool, nativeInvalidationObserved: Bool,
                writeState: HanlinAppleNFCWriteState, writeCallbackObserved: Bool,
                nativeStatusRawValue: UInt? = nil, capacityBytes: Int? = nil,
                tagAvailable: Bool? = nil, message: HanlinAppleNFCMessage? = nil,
                nativeMessageLength: Int? = nil, nativeError: HanlinAppleNFCNativeError? = nil,
                nativeInvalidationError: HanlinAppleNFCNativeError? = nil,
                contextError: HanlinAppleNFCNativeError? = nil) {
        self.operation = operation; self.termination = termination
        self.startedAt = startedAt; self.finishedAt = finishedAt
        self.sessionBegan = sessionBegan; self.sessionBecameActive = sessionBecameActive
        self.nativeInvalidationObserved = nativeInvalidationObserved
        self.writeState = writeState; self.writeCallbackObserved = writeCallbackObserved
        self.nativeStatusRawValue = nativeStatusRawValue; self.capacityBytes = capacityBytes
        self.tagAvailable = tagAvailable; self.message = message
        self.nativeMessageLength = nativeMessageLength; self.nativeError = nativeError
        self.nativeInvalidationError = nativeInvalidationError; self.contextError = contextError
        automaticRetryAllowed = false
    }
}

public enum HanlinAppleNFCError: Error, Equatable, Sendable {
    case invalidRequest(String)
    case unsupportedPlatform
    case unavailable
    case requiresForeground
    case missingUsageDescription
}

/// Actual session bookkeeping shared by the native callback path and its
/// focused regression tests. It neither creates a session nor simulates a tag.
struct HanlinAppleNFCTerminalState {
    private(set) var termination: HanlinAppleNFCTermination?
    private(set) var nativeError: HanlinAppleNFCNativeError?
    private(set) var contextError: HanlinAppleNFCNativeError?
    private(set) var writeState: HanlinAppleNFCWriteState = .notSubmitted
    private(set) var writeCallbackObserved = false

    mutating func select(_ cause: HanlinAppleNFCTermination,
                         error: HanlinAppleNFCNativeError? = nil) {
        guard termination == nil else { return }
        termination = cause; nativeError = error
    }

    mutating func contextFailed(_ error: HanlinAppleNFCNativeError) {
        contextError = contextError ?? error
        select(.contextInvalidated)
    }

    mutating func submittedWrite() {
        guard writeState == .notSubmitted, termination == nil else { return }
        writeState = .submittedOutcomeUnknown
    }

    mutating func observedWrite(error: HanlinAppleNFCNativeError?) {
        guard writeState != .notSubmitted, !writeCallbackObserved else { return }
        writeCallbackObserved = true
        writeState = error == nil ? .succeeded : .failedOutcomeUnknown
        if let error, nativeError == nil { nativeError = error }
        select(error == nil ? .completed : .nativeFailure, error: error)
    }
}


extension HanlinAppleNFCResult {
    /// Preserve the operation's receipt while removing read data from a context
    /// that no longer authorizes its disclosure. The native finish path uses it.
    func redactingReadAfterContextFailure() -> Self {
        guard operation == .readNDEF, contextError != nil else { return self }
        return .init(operation: operation, termination: termination,
                     startedAt: startedAt, finishedAt: finishedAt, sessionBegan: sessionBegan,
                     sessionBecameActive: sessionBecameActive,
                     nativeInvalidationObserved: nativeInvalidationObserved,
                     writeState: writeState, writeCallbackObserved: writeCallbackObserved,
                     nativeStatusRawValue: nil, capacityBytes: nil, tagAvailable: nil,
                     message: nil, nativeMessageLength: nil, nativeError: nativeError,
                     nativeInvalidationError: nativeInvalidationError, contextError: contextError)
    }
}
