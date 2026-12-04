import Foundation

public enum HanlinLocationOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status"
    case requestAccess = "request_access"
    case requestFullAccuracy = "request_full_accuracy"
    case currentLocation = "current_location"
    case geocodeAddress = "geocode_address"
    case reverseGeocode = "reverse_geocode"
    case distance

    var requestKeys: Set<String> {
        let keys: [String]
        switch self {
        case .authorizationStatus, .requestAccess: keys = []
        case .requestFullAccuracy: keys = ["purposeKey"]
        case .currentLocation:
            keys = ["forceRequest", "maximumAgeSeconds", "maximumHorizontalAccuracyMeters", "configuration"]
        case .geocodeAddress: keys = ["address", "localeIdentifier"]
        case .reverseGeocode: keys = ["coordinate", "localeIdentifier"]
        case .distance: keys = ["coordinate", "destination"]
        }
        return Set(keys + ["operation"])
    }
}

public enum HanlinAppleLocationConfiguration: String, Codable, CaseIterable, Sendable {
    case `default`
    case automotiveNavigation
    case otherNavigation
    case fitness
    case airborne
    case maritime
}

public struct HanlinLocationOperationRequest: Codable, Sendable {
    public var operation: HanlinLocationOperation
    public var address: String?
    public var localeIdentifier: String?
    public var coordinate: HanlinAppleCoordinate?
    public var destination: HanlinAppleCoordinate?
    public var forceRequest: Bool?
    public var maximumAgeSeconds: Double?
    public var maximumHorizontalAccuracyMeters: Double?
    public var configuration: HanlinAppleLocationConfiguration?
    public var purposeKey: String?

    public init(operation: HanlinLocationOperation, address: String? = nil, localeIdentifier: String? = nil,
                coordinate: HanlinAppleCoordinate? = nil, destination: HanlinAppleCoordinate? = nil,
                forceRequest: Bool? = nil, maximumAgeSeconds: Double? = nil,
                maximumHorizontalAccuracyMeters: Double? = nil,
                configuration: HanlinAppleLocationConfiguration? = nil, purposeKey: String? = nil) {
        self.operation = operation; self.address = address; self.localeIdentifier = localeIdentifier
        self.coordinate = coordinate; self.destination = destination; self.forceRequest = forceRequest
        self.maximumAgeSeconds = maximumAgeSeconds
        self.maximumHorizontalAccuracyMeters = maximumHorizontalAccuracyMeters
        self.configuration = configuration; self.purposeKey = purposeKey
    }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }

    public static func decode(_ json: String, inputBudget: HanlinAppleLocationInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let value = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try HanlinAppleWireRequest.validateObject(data, keys: value.operation.requestKeys)
        try value.validate(inputBudget: inputBudget)
        return value
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleLocationInputBudget) throws {
        try inputBudget.validateInput(self)
        // Typed requests already have typed nested coordinates. Check presence
        // directly instead of allocating an encoded copy of all caller strings.
        var presentKeys: Set<String> = ["operation"]
        if address != nil { presentKeys.insert("address") }
        if localeIdentifier != nil { presentKeys.insert("localeIdentifier") }
        if coordinate != nil { presentKeys.insert("coordinate") }
        if destination != nil { presentKeys.insert("destination") }
        if forceRequest != nil { presentKeys.insert("forceRequest") }
        if maximumAgeSeconds != nil { presentKeys.insert("maximumAgeSeconds") }
        if maximumHorizontalAccuracyMeters != nil { presentKeys.insert("maximumHorizontalAccuracyMeters") }
        if configuration != nil { presentKeys.insert("configuration") }
        if purposeKey != nil { presentKeys.insert("purposeKey") }
        guard presentKeys.isSubset(of: operation.requestKeys) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_or_nonobject_apple_request")
        }
        try coordinate?.validate(); try destination?.validate()
        for value in [maximumAgeSeconds, maximumHorizontalAccuracyMeters].compactMap({ $0 }) {
            guard value.isFinite, value >= 0 else {
                throw HanlinAppleDeviceServiceError.invalidRequest("nonnegative_finite_location_constraint")
            }
        }
        if let localeIdentifier, localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw HanlinAppleDeviceServiceError.invalidRequest("location_locale")
        }
        switch operation {
        case .authorizationStatus, .requestAccess, .currentLocation: break
        case .requestFullAccuracy:
            guard let purposeKey, !purposeKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("location_accuracy_purpose_key")
            }
        case .geocodeAddress:
            guard let address, !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("geocoding_address")
            }
        case .reverseGeocode:
            guard coordinate != nil else { throw HanlinAppleDeviceServiceError.invalidRequest("coordinate_required") }
        case .distance:
            guard coordinate != nil, destination != nil else {
                throw HanlinAppleDeviceServiceError.invalidRequest("distance_endpoints")
            }
        }
    }
}

public struct HanlinAppleLocationAuthorization: Codable, Hashable, Sendable {
    public let authorizationStatus: String
    public let accuracyAuthorization: String
    public let locationServicesEnabled: Bool
    public let granted: Bool
}

public struct HanlinLocationOperationResult: Codable, Sendable {
    public let operation: HanlinLocationOperation
    public var authorization: HanlinAppleLocationAuthorization?
    public var location: HanlinScriptLocationValue?
    public var placemarks: [HanlinScriptPlacemarkValue] = []
    public var distanceMeters: Double?
}
