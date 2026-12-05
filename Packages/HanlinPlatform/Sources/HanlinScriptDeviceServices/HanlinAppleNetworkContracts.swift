import Foundation

/// Options for one fresh system network-path observation. No endpoint, interface
/// preference, cached path or caller-supplied permission participates.
public struct HanlinAppleNetworkInformationRequest: Codable, Hashable, Sendable {
    public static let maximumWireBytes = 65_536
    public static let defaultTimeoutSeconds = 5.0
    public static let maximumTimeoutSeconds = 30.0
    public let timeoutSeconds: Double

    public init(timeoutSeconds: Double = Self.defaultTimeoutSeconds) {
        self.timeoutSeconds = timeoutSeconds
    }

    public func validate() throws {
        guard timeoutSeconds.isFinite, timeoutSeconds > 0,
              timeoutSeconds <= Self.maximumTimeoutSeconds else {
            throw HanlinAppleNetworkError.invalidRequest("timeout_seconds")
        }
    }

    public static func decode(_ json: String) throws -> Self {
        guard json.utf8.count <= maximumWireBytes else {
            throw HanlinAppleNetworkError.invalidRequest("request_byte_limit")
        }
        return try JSONDecoder().decode(Self.self, from: Data(json.utf8))
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: NetworkKey.self)
        guard Set(fields.allKeys.map(\.stringValue)).isSubset(of: ["timeoutSeconds"]) else {
            throw HanlinAppleNetworkError.invalidRequest("unknown_fields")
        }
        let key = NetworkKey("timeoutSeconds")
        timeoutSeconds = fields.contains(key)
            ? try fields.decode(Double.self, forKey: key) : Self.defaultTimeoutSeconds
        try validate()
    }

    public func encode(to encoder: any Encoder) throws {
        try validate()
        var fields = encoder.container(keyedBy: NetworkKey.self)
        try fields.encode(timeoutSeconds, forKey: NetworkKey("timeoutSeconds"))
    }

    private struct NetworkKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ stringValue: String) { self.stringValue = stringValue }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
}

public enum HanlinAppleNetworkStatus: String, Codable, CaseIterable, Sendable {
    case satisfied, unsatisfied
    case requiresConnection = "requires_connection"
    case unknown
}

public enum HanlinAppleNetworkUnsatisfiedReason: String, Codable, CaseIterable, Sendable {
    case notAvailable = "not_available"
    case cellularDenied = "cellular_denied"
    case wifiDenied = "wifi_denied"
    case localNetworkDenied = "local_network_denied"
    case vpnInactive = "vpn_inactive"
    case unknown
}

public enum HanlinAppleNetworkInterfaceType: String, Codable, CaseIterable, Sendable {
    case other, wifi, cellular, loopback
    case wiredEthernet = "wired_ethernet"
    case unknown
}

public enum HanlinAppleNetworkLinkQuality: String, Codable, CaseIterable, Sendable {
    case unknown, minimal, moderate, good
}

/// Interface identity supplied by Network.framework, not an SSID or IP address.
public struct HanlinAppleNetworkInterface: Codable, Hashable, Sendable {
    public let name: String
    public let index: Int
    public let type: HanlinAppleNetworkInterfaceType
}

/// An immutable copy of one actual native path update. A satisfied path describes
/// the system route; it is not a successful Internet or application-server request.
public struct HanlinAppleNetworkInformation: Codable, Hashable, Sendable {
    public let observedAt: Date
    public let status: HanlinAppleNetworkStatus
    public let unsatisfiedReason: HanlinAppleNetworkUnsatisfiedReason?
    public let isExpensive: Bool
    public let isConstrained: Bool
    /// Absent where the public native API is unavailable, never inferred.
    public let isUltraConstrained: Bool?
    /// Absent where the public native API is unavailable. Native unknown stays unknown.
    public let linkQuality: HanlinAppleNetworkLinkQuality?
    public let supportsIPv4: Bool
    public let supportsIPv6: Bool
    public let supportsDNS: Bool
    /// Native order and interface identities are retained.
    public let availableInterfaces: [HanlinAppleNetworkInterface]
    /// Results of native usesInterfaceType checks, not per-interface connectivity.
    public let usedInterfaceTypes: [HanlinAppleNetworkInterfaceType]
}

public enum HanlinAppleNetworkError: Error, Equatable, Sendable {
    case invalidRequest(String)
    case timedOut
    case unsupportedByPlatform
}
