import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// A local user opt-in, never a serialized permission or a substitute for host consent.
public struct HanlinExternalAccess: Sendable {
    public let sessionID: UUID
    public let context: HanlinHostContext
    public let allowedAliases: Set<String>
    public let allowsSelection: Bool
    public let allowsWrites: Bool
    public let expiresAt: Date

    public init(session: HanlinHostSession, allowedAliases: Set<String>,
                allowsSelection: Bool = false, allowsWrites: Bool = false, expiresAt: Date) {
        sessionID = session.id
        context = session.context
        self.allowedAliases = allowedAliases
        self.allowsSelection = allowsSelection
        self.allowsWrites = allowsWrites
        self.expiresAt = expiresAt
    }
}

/// The host must issue a dedicated external session, with a fresh ID on every reconnection.
/// Reuse the same conversation ID and original dispatcher; never reuse an embedded session ID.
public struct HanlinExternalActivation: Sendable {
    public let session: HanlinHostSession
    public let access: HanlinExternalAccess
    public init(session: HanlinHostSession, access: HanlinExternalAccess) {
        self.session = session
        self.access = access
    }
}

public struct HanlinBridgeDeviceIdentity: Sendable {
    public let deviceID: String
    public let deviceName: String
    public let appName: String

    public init(deviceID: String, deviceName: String, appName: String) throws {
        guard [deviceID, deviceName, appName].allSatisfy({
            !$0.isEmpty && $0.utf8.count <= 128 && !$0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        }) else { throw HanlinExternalBridgeError.invalidConfiguration }
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.appName = appName
    }
}

public struct HanlinBridgeInvocation: Codable, Equatable, Sendable {
    public let requestID: UUID
    public let runID: UUID
    public let step: Int
    public let providerCallID: String
    public let routeID: String
    public let sessionID: UUID
    public let context: HanlinHostContext
    public let capabilityRevision: String
    public let alias: String
    public let argumentsJSON: String
    public let expectedRevision: String?
    public let deadline: Date

    public init(requestID: UUID, runID: UUID, step: Int = 0, providerCallID: String,
                routeID: String, sessionID: UUID, context: HanlinHostContext,
                capabilityRevision: String, alias: String, argumentsJSON: String,
                expectedRevision: String? = nil, deadline: Date) {
        self.requestID = requestID; self.runID = runID; self.step = step
        self.providerCallID = providerCallID; self.routeID = routeID; self.sessionID = sessionID
        self.context = context; self.capabilityRevision = capabilityRevision
        self.alias = alias; self.argumentsJSON = argumentsJSON
        self.expectedRevision = expectedRevision; self.deadline = deadline
    }
}

enum HanlinBridgeCommand: Decodable, Sendable {
    case invoke(HanlinBridgeInvocation)
    case cancel(UUID)
    private enum CodingKeys: String, CodingKey { case kind, requestID }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "invoke": self = .invoke(try HanlinBridgeInvocation(from: decoder))
        case "cancel": self = .cancel(try container.decode(UUID.self, forKey: .requestID))
        default: throw HanlinExternalBridgeError.invalidEnvelope
        }
    }
}

struct HanlinBridgeLease: Decodable, Sendable {
    let wireVersion: Int
    let routeID: String
    let leaseExpiresAt: Date
    let heartbeatIntervalSeconds: Int
}
struct HanlinBridgePoll: Decodable, Sendable {
    let commands: [HanlinBridgeCommand]
    let leaseExpiresAt: Date
    let clientNames: [String]?
}
struct HanlinBridgeHeartbeat: Decodable, Sendable {
    let leaseExpiresAt: Date
    let clientNames: [String]?
}
struct HanlinBridgeAcknowledgement: Decodable, Sendable {
    let accepted: Bool?
    let revoked: Bool?
}

enum HanlinBridgeWire {
    // Shared wire-v1 bounds leave room for the original receipt and outer envelope.
    static let maximumBytes = 524_288
    static let maximumArgumentsBytes = 131_072
    static let maximumResultBytes = 196_608
    static let maximumTools = 64

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: value) { return date }
            let standard = ISO8601DateFormatter()
            guard let date = standard.date(from: value) else {
                throw HanlinExternalBridgeError.invalidEnvelope
            }
            return date
        }
        return decoder
    }

    static func json<T: Encodable>(_ value: T) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(encoder().encode(value))
    }

    static func route(_ routeID: String, sessionID: UUID) -> HanlinObject<HanlinJSONValue> {
        ["routeID": .string(routeID), "sessionID": .string(sessionID.uuidString)]
    }

    static func exact(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }
}

public enum HanlinBridgeSceneAvailability: Sendable {
    case visible, foregroundInactive, background, locked
    public var permitsLiveConnection: Bool {
        switch self {
        case .visible, .foregroundInactive: true
        case .background, .locked: false
        }
    }
}
