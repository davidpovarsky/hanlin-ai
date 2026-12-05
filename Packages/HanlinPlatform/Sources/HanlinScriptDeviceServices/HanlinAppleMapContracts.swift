import Foundation

public struct HanlinAppleCoordinate: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) { self.latitude = latitude; self.longitude = longitude }

    public func validate() throws {
        guard latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude),
              (-180...180).contains(longitude) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("coordinate_out_of_range")
        }
    }
}

public struct HanlinAppleMapRegion: Codable, Hashable, Sendable {
    public var center: HanlinAppleCoordinate
    public var latitudeDelta: Double
    public var longitudeDelta: Double
    public init(center: HanlinAppleCoordinate, latitudeDelta: Double, longitudeDelta: Double) {
        self.center = center; self.latitudeDelta = latitudeDelta; self.longitudeDelta = longitudeDelta
    }
    public func validate() throws {
        try center.validate()
        guard latitudeDelta.isFinite, longitudeDelta.isFinite,
              latitudeDelta > 0, latitudeDelta <= 180, longitudeDelta > 0, longitudeDelta <= 360 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_region_span")
        }
    }
}

public enum HanlinMapOperation: String, Codable, CaseIterable, Sendable {
    case search
    case nearby
    case directions
    case eta
    case categories
    case mapURL = "map_url"

    var requestKeys: Set<String> {
        let fields: [String]
        switch self {
        case .search: fields = ["query", "region", "categories", "excludedCategories", "resultTypes", "regionPriority"]
        case .nearby: fields = ["coordinate", "radiusMeters", "region", "categories", "excludedCategories"]
        case .directions: fields = ["source", "destination", "transport", "alternateRoutes", "departureDate", "arrivalDate", "avoidTolls", "avoidHighways", "includeGeometry"]
        case .eta: fields = ["source", "destination", "transport", "departureDate", "arrivalDate", "avoidTolls", "avoidHighways"]
        case .categories: fields = []
        case .mapURL: fields = ["coordinate", "name", "source", "destination", "transport"]
        }
        return Set(fields + ["operation"])
    }
}

public struct HanlinMapOperationRequest: Codable, Sendable {
    public var operation: HanlinMapOperation
    public var query: String?
    public var coordinate: HanlinAppleCoordinate?
    public var region: HanlinAppleMapRegion?
    public var radiusMeters: Double?
    public var categories: [String]?
    public var excludedCategories: [String]?
    public var resultTypes: [String]?
    public var regionPriority: String?
    public var source: HanlinAppleCoordinate?
    public var destination: HanlinAppleCoordinate?
    public var transport: String?
    public var alternateRoutes: Bool?
    public var departureDate: Date?
    public var arrivalDate: Date?
    public var avoidTolls: Bool?
    public var avoidHighways: Bool?
    public var includeGeometry: Bool?
    public var name: String?

    public init(operation: HanlinMapOperation, query: String? = nil,
                coordinate: HanlinAppleCoordinate? = nil, region: HanlinAppleMapRegion? = nil,
                radiusMeters: Double? = nil, categories: [String]? = nil, excludedCategories: [String]? = nil,
                resultTypes: [String]? = nil, regionPriority: String? = nil,
                source: HanlinAppleCoordinate? = nil, destination: HanlinAppleCoordinate? = nil,
                transport: String? = nil, alternateRoutes: Bool? = nil,
                departureDate: Date? = nil, arrivalDate: Date? = nil,
                avoidTolls: Bool? = nil, avoidHighways: Bool? = nil,
                includeGeometry: Bool? = nil, name: String? = nil) {
        self.operation = operation; self.query = query; self.coordinate = coordinate; self.region = region
        self.radiusMeters = radiusMeters; self.categories = categories; self.excludedCategories = excludedCategories
        self.resultTypes = resultTypes; self.regionPriority = regionPriority
        self.source = source; self.destination = destination; self.transport = transport
        self.alternateRoutes = alternateRoutes; self.departureDate = departureDate; self.arrivalDate = arrivalDate
        self.avoidTolls = avoidTolls; self.avoidHighways = avoidHighways
        self.includeGeometry = includeGeometry; self.name = name
    }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }

    public static func decode(_ json: String, inputBudget: HanlinAppleMapInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        try HanlinAppleWireRequest.validateObject(data, keys: [
            "operation", "query", "coordinate", "region", "radiusMeters", "categories", "excludedCategories",
            "resultTypes", "regionPriority", "source", "destination", "transport", "alternateRoutes",
            "departureDate", "arrivalDate", "avoidTolls", "avoidHighways", "includeGeometry", "name"
        ])
        let value = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try value.validate(inputBudget: inputBudget)
        return value
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleMapInputBudget) throws {
        try inputBudget.validateRequestValues(self)
        let data = try JSONEncoder().encode(self)
        try inputBudget.validateWireByteCount(data.count)
        try HanlinAppleWireRequest.validateObject(data, keys: operation.requestKeys)
        try coordinate?.validate(); try region?.validate(); try source?.validate(); try destination?.validate()
        if let radiusMeters, !radiusMeters.isFinite || radiusMeters <= 0 {
            throw HanlinAppleDeviceServiceError.invalidRequest("positive_map_radius")
        }
        if categories != nil && excludedCategories != nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("conflicting_map_category_filters")
        }
        if let resultTypes, !Set(resultTypes).isSubset(of: ["address", "pointOfInterest", "physicalFeature"]) {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_result_types")
        }
        if let regionPriority, !["default", "required"].contains(regionPriority) {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_region_priority")
        }
        if regionPriority == "required", region == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_region_required")
        }
        if let transport, !["automobile", "walking", "transit", "cycling", "any"].contains(transport) {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_transport")
        }
        if [departureDate, arrivalDate].compactMap({ $0 }).contains(where: { !$0.timeIntervalSince1970.isFinite }) {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_route_date")
        }
        if departureDate != nil && arrivalDate != nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("choose_departure_or_arrival")
        }
        switch operation {
        case .search:
            guard let query, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("map_search_query")
            }
        case .nearby:
            guard region != nil ? (coordinate == nil && radiusMeters == nil) : (coordinate != nil && radiusMeters != nil) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("nearby_requires_region_or_coordinate_radius")
            }
        case .directions, .eta:
            guard source != nil, destination != nil else {
                throw HanlinAppleDeviceServiceError.invalidRequest("map_route_endpoints")
            }
            if operation == .directions && transport == "transit" {
                throw HanlinAppleDeviceServiceError.invalidRequest("transit_supports_eta_or_native_maps_only")
            }
        case .mapURL:
            guard coordinate != nil ? (source == nil && destination == nil) : destination != nil else {
                throw HanlinAppleDeviceServiceError.invalidRequest("map_url_requires_place_or_route")
            }
        case .categories: break
        }
    }
}

/// Shared wire validation for native service DTOs; this is not an execution registry.
enum HanlinAppleWireRequest {
    static func validateObject(_ data: Data, keys: Set<String>) throws {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys).isSubset(of: keys) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_or_nonobject_apple_request")
        }
        for name in ["coordinate", "source", "destination"] {
            if let value = object[name] as? [String: Any],
               !Set(value.keys).isSubset(of: ["latitude", "longitude"]) {
                throw HanlinAppleDeviceServiceError.invalidRequest("unknown_coordinate_field")
            }
        }
        if let region = object["region"] as? [String: Any] {
            guard Set(region.keys).isSubset(of: ["center", "latitudeDelta", "longitudeDelta"]) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("unknown_region_field")
            }
            if let center = region["center"] as? [String: Any],
               !Set(center.keys).isSubset(of: ["latitude", "longitude"]) {
                throw HanlinAppleDeviceServiceError.invalidRequest("unknown_region_center_field")
            }
        }
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { input in
            let container = try input.singleValueContainer()
            let text = try container.decode(String.self)
            guard text.contains("T"), text.range(of: "(?:Z|[+-][0-9]{2}:[0-9]{2})$", options: .regularExpression) != nil else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Timestamp requires an explicit time zone.")
            }
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: container,
                debugDescription: "Expected an ISO 8601 timestamp with an explicit time zone.")
        }
        return decoder
    }
}

public struct HanlinAppleMapItemValue: Codable, Hashable, Sendable {
    public let identifier: String?
    public let name: String?
    public let coordinate: HanlinAppleCoordinate
    public let phoneNumber: String?
    public let url: String?
    public let timeZoneIdentifier: String?
    public let category: String?
    public let address: String?
    public let city: String?
    public let country: String?
    public let countryCode: String?
    public let mapURL: String
}

public struct HanlinAppleMapStep: Codable, Hashable, Sendable {
    public let instructions: String
    public let notice: String?
    public let distanceMeters: Double
    public let transport: String
    public let geometry: [HanlinAppleCoordinate]?
}

public struct HanlinAppleMapRoute: Codable, Hashable, Sendable {
    public let name: String
    public let distanceMeters: Double
    public let expectedTravelTimeSeconds: Double
    public let transport: String
    public let hasTolls: Bool
    public let hasHighways: Bool
    public let advisoryNotices: [String]
    public let steps: [HanlinAppleMapStep]
    public let geometry: [HanlinAppleCoordinate]?
}

public struct HanlinAppleMapETA: Codable, Hashable, Sendable {
    public let distanceMeters: Double
    public let expectedTravelTimeSeconds: Double
    public let expectedArrivalDate: Date
    public let expectedDepartureDate: Date
    public let transport: String
}

public struct HanlinAppleMapCategory: Codable, Hashable, Sendable {
    public let name: String
    public let rawValue: String
}

public struct HanlinMapOperationResult: Codable, Sendable {
    public let operation: HanlinMapOperation
    public var items: [HanlinAppleMapItemValue] = []
    public var routes: [HanlinAppleMapRoute] = []
    public var eta: HanlinAppleMapETA?
    public var categories: [HanlinAppleMapCategory] = []
    public var mapURL: String?
}
