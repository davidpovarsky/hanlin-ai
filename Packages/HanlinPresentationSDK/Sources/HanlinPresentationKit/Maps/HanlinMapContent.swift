import Foundation

/// Display validation only. These values do not authorize a Maps operation or
/// establish that a point came from Apple; the original producer retains that proof.
public enum HanlinMapContentError: Error, Equatable, Sendable {
    case unsupportedVersion(Int)
    case invalidCoordinate
    case invalidPointIdentity
    case invalidRouteIdentity
    case incompleteRouteGeometry
    case invalidRouteMeasurement
}

public struct HanlinMapCoordinate: Codable, Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) throws {
        guard latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            throw HanlinMapContentError.invalidCoordinate
        }
        self.latitude = latitude
        self.longitude = longitude
    }

    private enum CodingKeys: String, CodingKey { case latitude, longitude }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(latitude: values.decode(Double.self, forKey: .latitude),
                      longitude: values.decode(Double.self, forKey: .longitude))
    }
}

/// id identifies one occurrence in the caller's original display source.
/// providerIdentifier is an optional, opaque identifier actually returned by the
/// provider. Equal/missing provider identifiers never combine display occurrences.
public struct HanlinMapPoint: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let sourceIndex: Int
    public let providerIdentifier: String?
    public let name: String
    public let coordinate: HanlinMapCoordinate

    public init(id: String, sourceIndex: Int, providerIdentifier: String? = nil,
                name: String, coordinate: HanlinMapCoordinate) {
        self.id = id
        self.sourceIndex = sourceIndex
        self.providerIdentifier = providerIdentifier
        self.name = name
        self.coordinate = coordinate
    }
}

/// Geometry is the complete supplied polyline, in its original order. nil means
/// that no geometry was supplied; the view must not join arbitrary endpoints.
/// Optional measurements remain absent when the producer did not provide them.
public struct HanlinMapRoute: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let sourceIndex: Int
    public let name: String?
    public let distance: Double?
    public let expectedTravelTime: Double?
    public let geometry: [HanlinMapCoordinate]?

    public init(id: String, sourceIndex: Int, name: String? = nil,
                distance: Double? = nil, expectedTravelTime: Double? = nil,
                geometry: [HanlinMapCoordinate]? = nil) {
        self.id = id
        self.sourceIndex = sourceIndex
        self.name = name
        self.distance = distance
        self.expectedTravelTime = expectedTravelTime
        self.geometry = geometry
    }
}

/// The single versioned display value shared by existing chat Maps and native
/// result cards. It contains no callback, permission, provider claim or URL action.
/// The original caller retains source/receipt provenance and explicit Open actions.
///
/// Construction and decoding reject ambiguous identities or malformed geometry
/// as a whole. No point is silently dropped, renumbered, clamped or capped.
public struct HanlinMapContent: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public let version: Int
    public let points: [HanlinMapPoint]
    public let routes: [HanlinMapRoute]

    public init(points: [HanlinMapPoint], routes: [HanlinMapRoute] = []) throws {
        var pointIDs = Set<String>(), pointIndices = Set<Int>()
        for point in points {
            guard Self.validIdentity(point.id, sourceIndex: point.sourceIndex),
                  pointIDs.insert(point.id).inserted,
                  pointIndices.insert(point.sourceIndex).inserted else {
                throw HanlinMapContentError.invalidPointIdentity
            }
        }
        var routeIDs = Set<String>(), routeIndices = Set<Int>()
        for route in routes {
            guard Self.validIdentity(route.id, sourceIndex: route.sourceIndex),
                  routeIDs.insert(route.id).inserted,
                  routeIndices.insert(route.sourceIndex).inserted else {
                throw HanlinMapContentError.invalidRouteIdentity
            }
            if let geometry = route.geometry, geometry.count < 2 {
                throw HanlinMapContentError.incompleteRouteGeometry
            }
            for measurement in [route.distance, route.expectedTravelTime] {
                if let measurement, !measurement.isFinite || measurement < 0 {
                    throw HanlinMapContentError.invalidRouteMeasurement
                }
            }
        }
        version = Self.currentVersion
        self.points = points
        self.routes = routes
    }

    public func point(id: String) -> HanlinMapPoint? {
        points.first { $0.id == id }
    }

    private static func validIdentity(_ id: String, sourceIndex: Int) -> Bool {
        !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && sourceIndex >= 0 && sourceIndex < Int.max
    }

    private enum CodingKeys: String, CodingKey { case version, points, routes }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let version = try values.decode(Int.self, forKey: .version)
        guard version == Self.currentVersion else {
            throw HanlinMapContentError.unsupportedVersion(version)
        }
        try self.init(points: values.decode([HanlinMapPoint].self, forKey: .points),
                      routes: values.decode([HanlinMapRoute].self, forKey: .routes))
    }
}
