#if os(iOS)
import CoreLocation
import Foundation
import MapKit

/// The shared MapKit implementation used by direct Swift and existing host brokers.
@MainActor
public final class HanlinAppleMapsService {
    public init() {}

    public func execute(_ request: HanlinMapOperationRequest) async throws -> HanlinMapOperationResult {
        try await execute(request, inputBudget: .standard)
    }

    public func execute(_ request: HanlinMapOperationRequest,
                        inputBudget: HanlinAppleMapInputBudget) async throws -> HanlinMapOperationResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        var result = HanlinMapOperationResult(operation: request.operation)
        switch request.operation {
        case .search, .nearby:
            result.items = try await searchNative(request, inputBudget: inputBudget).map(Self.item)
        case .directions:
            let directions = MKDirections(request: try Self.directionsRequest(request))
            let cancellation = HanlinAppleMapRequestCancellation { directions.cancel() }
            let response = try await withTaskCancellationHandler {
                try Task.checkCancellation()
                return try await directions.calculate()
            } onCancel: { cancellation.cancel() }
            try Task.checkCancellation()
            result.items = [Self.item(response.source), Self.item(response.destination)]
            result.routes = response.routes.map { Self.route($0, geometry: request.includeGeometry ?? false) }
        case .eta:
            let directions = MKDirections(request: try Self.directionsRequest(request))
            let cancellation = HanlinAppleMapRequestCancellation { directions.cancel() }
            let response = try await withTaskCancellationHandler {
                try Task.checkCancellation()
                return try await directions.calculateETA()
            } onCancel: { cancellation.cancel() }
            try Task.checkCancellation()
            result.items = [Self.item(response.source), Self.item(response.destination)]
            result.eta = .init(distanceMeters: response.distance,
                               expectedTravelTimeSeconds: response.expectedTravelTime,
                               expectedArrivalDate: response.expectedArrivalDate,
                               expectedDepartureDate: response.expectedDepartureDate,
                               transport: Self.transportName(response.transportType))
        case .categories:
            result.categories = Self.pointOfInterestCategories.map {
                .init(name: $0.key, rawValue: $0.value.rawValue)
            }.sorted { $0.name < $1.name }
        case .mapURL:
            result.mapURL = try Self.mapsURL(request, inputBudget: inputBudget).absoluteString
        }
        return result
    }

    /// Legacy host consumers requiring MKMapItem values delegate here rather than
    /// issue another search or reconstruct place data from lossy JSON.
    public func searchNative(_ request: HanlinMapOperationRequest) async throws -> [MKMapItem] {
        try await searchNative(request, inputBudget: .standard)
    }

    public func searchNative(_ request: HanlinMapOperationRequest,
                             inputBudget: HanlinAppleMapInputBudget) async throws -> [MKMapItem] {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        let search: MKLocalSearch
        switch request.operation {
        case .search:
            let native = MKLocalSearch.Request()
            native.naturalLanguageQuery = request.query
            if let region = request.region { native.region = Self.region(region) }
            if request.regionPriority == "required" { native.regionPriority = .required }
            if let types = request.resultTypes {
                var resultTypes: MKLocalSearch.ResultType = []
                if types.contains("address") { resultTypes.insert(.address) }
                if types.contains("pointOfInterest") { resultTypes.insert(.pointOfInterest) }
                if types.contains("physicalFeature") { resultTypes.insert(.physicalFeature) }
                native.resultTypes = resultTypes
            }
            native.pointOfInterestFilter = try Self.categoryFilter(request)
            search = MKLocalSearch(request: native)
        case .nearby:
            let native: MKLocalPointsOfInterestRequest
            if let region = request.region {
                native = .init(coordinateRegion: Self.region(region))
            } else if let coordinate = request.coordinate, let radius = request.radiusMeters {
                guard radius <= MKLocalPointsOfInterestRequest.maxRadius else {
                    throw HanlinAppleDeviceServiceError.invalidRequest(
                        "radius_exceeds_MapKit_maximum_\(MKLocalPointsOfInterestRequest.maxRadius)_meters"
                    )
                }
                native = .init(center: Self.coordinate(coordinate), radius: radius)
            } else { throw HanlinAppleDeviceServiceError.invalidRequest("nearby_region") }
            native.pointOfInterestFilter = try Self.categoryFilter(request)
            search = MKLocalSearch(request: native)
        default: throw HanlinAppleDeviceServiceError.invalidRequest("search_operation_required")
        }
        let cancellation = HanlinAppleMapRequestCancellation { search.cancel() }
        let response = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await search.start()
        } onCancel: { cancellation.cancel() }
        try Task.checkCancellation()
        return response.mapItems
    }

    public static func mapsURL(_ request: HanlinMapOperationRequest) throws -> URL {
        try mapsURL(request, inputBudget: .standard)
    }

    public static func mapsURL(_ request: HanlinMapOperationRequest,
                               inputBudget: HanlinAppleMapInputBudget) throws -> URL {
        try request.validate(inputBudget: inputBudget)
        guard request.operation == .mapURL else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_url_operation_required")
        }
        var url = URLComponents()
        url.scheme = "https"; url.host = "maps.apple.com"
        var parameters: [URLQueryItem] = []
        if let place = request.coordinate {
            url.path = "/place"
            parameters.append(.init(name: "coordinate", value: pair(place)))
            if let name = request.name { parameters.append(.init(name: "name", value: name)) }
        } else if let destination = request.destination {
            url.path = "/directions"
            if let source = request.source { parameters.append(.init(name: "source", value: pair(source))) }
            parameters.append(.init(name: "destination", value: pair(destination)))
            let mode: String?
            switch request.transport {
            case "automobile": mode = "driving"
            case "walking", "transit", "cycling": mode = request.transport
            default: mode = nil
            }
            if let mode { parameters.append(.init(name: "mode", value: mode)) }
        }
        url.queryItems = parameters
        guard let value = url.url else { throw HanlinAppleDeviceServiceError.invalidRequest("map_url") }
        return value
    }

    private static func categoryFilter(_ request: HanlinMapOperationRequest) throws -> MKPointOfInterestFilter? {
        func values(_ names: [String]) throws -> [MKPointOfInterestCategory] {
            try names.map { name in
                if let value = pointOfInterestCategories[name] { return value }
                if let value = pointOfInterestCategories.values.first(where: { $0.rawValue == name }) { return value }
                throw HanlinAppleDeviceServiceError.invalidRequest("unknown_point_of_interest_category_\(name)")
            }
        }
        if let included = request.categories { return try .init(including: values(included)) }
        if let excluded = request.excludedCategories { return try .init(excluding: values(excluded)) }
        return nil
    }

    private static func directionsRequest(_ request: HanlinMapOperationRequest) throws -> MKDirections.Request {
        guard let source = request.source, let destination = request.destination else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_route_endpoints")
        }
        let value = MKDirections.Request()
        value.source = MKMapItem(location: location(source), address: nil)
        value.destination = MKMapItem(location: location(destination), address: nil)
        switch request.transport {
        case "automobile": value.transportType = .automobile
        case "walking": value.transportType = .walking
        case "cycling": value.transportType = .cycling
        case "transit": value.transportType = .transit
        default: value.transportType = .any
        }
        value.requestsAlternateRoutes = request.alternateRoutes ?? false
        value.departureDate = request.departureDate
        value.arrivalDate = request.arrivalDate
        value.tollPreference = request.avoidTolls == true ? .avoid : .any
        value.highwayPreference = request.avoidHighways == true ? .avoid : .any
        return value
    }

    private static func item(_ value: MKMapItem) -> HanlinAppleMapItemValue {
        let place = HanlinAppleCoordinate(latitude: value.location.coordinate.latitude,
                                          longitude: value.location.coordinate.longitude)
        var components = URLComponents()
        components.scheme = "https"; components.host = "maps.apple.com"; components.path = "/place"
        components.queryItems = [.init(name: "coordinate", value: pair(place))]
        if let identifier = value.identifier?.rawValue {
            components.queryItems?.append(.init(name: "place-id", value: identifier))
        }
        if let name = value.name { components.queryItems?.append(.init(name: "name", value: name)) }
        return .init(identifier: value.identifier?.rawValue, name: value.name, coordinate: place,
                     phoneNumber: value.phoneNumber, url: value.url?.absoluteString,
                     timeZoneIdentifier: value.timeZone?.identifier,
                     category: value.pointOfInterestCategory?.rawValue,
                     address: value.address?.fullAddress,
                     city: value.addressRepresentations?.cityName,
                     country: value.addressRepresentations?.regionName,
                     countryCode: value.addressRepresentations?.region?.identifier,
                     mapURL: components.url?.absoluteString ?? "https://maps.apple.com/")
    }

    private static func route(_ value: MKRoute, geometry: Bool) -> HanlinAppleMapRoute {
        .init(name: value.name, distanceMeters: value.distance,
              expectedTravelTimeSeconds: value.expectedTravelTime, transport: transportName(value.transportType),
              hasTolls: value.hasTolls, hasHighways: value.hasHighways, advisoryNotices: value.advisoryNotices,
              steps: value.steps.map {
                  .init(instructions: $0.instructions, notice: $0.notice, distanceMeters: $0.distance,
                        transport: transportName($0.transportType), geometry: geometry ? points($0.polyline) : nil)
              }, geometry: geometry ? points(value.polyline) : nil)
    }

    private static func points(_ polyline: MKPolyline) -> [HanlinAppleCoordinate] {
        let values = polyline.points()
        return (0..<polyline.pointCount).map {
            let coordinate = values[$0].coordinate
            return .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
    }

    private static func transportName(_ value: MKDirectionsTransportType) -> String {
        switch value {
        case .automobile: "automobile"
        case .walking: "walking"
        case .transit: "transit"
        case .cycling: "cycling"
        default: "any"
        }
    }

    private static func coordinate(_ value: HanlinAppleCoordinate) -> CLLocationCoordinate2D {
        .init(latitude: value.latitude, longitude: value.longitude)
    }
    private static func location(_ value: HanlinAppleCoordinate) -> CLLocation {
        .init(latitude: value.latitude, longitude: value.longitude)
    }
    private static func region(_ value: HanlinAppleMapRegion) -> MKCoordinateRegion {
        .init(center: coordinate(value.center),
              span: .init(latitudeDelta: value.latitudeDelta, longitudeDelta: value.longitudeDelta))
    }
    private static func pair(_ value: HanlinAppleCoordinate) -> String {
        "\(value.latitude),\(value.longitude)"
    }

    // All public point-of-interest constants in the installed iPhoneOS27 SDK.
    // Callers may use the stable name or the returned Apple raw value.
    private static let pointOfInterestCategories: [String: MKPointOfInterestCategory] = [
        "animalService": .animalService,
        "airport": .airport,
        "airportTerminal": .airportTerminal,
        "amusementPark": .amusementPark,
        "aquarium": .aquarium,
        "atm": .atm,
        "automotiveDealership": .automotiveDealership,
        "automotiveRepair": .automotiveRepair,
        "bakery": .bakery,
        "bank": .bank,
        "baseball": .baseball,
        "basketball": .basketball,
        "beach": .beach,
        "beauty": .beauty,
        "bowling": .bowling,
        "brewery": .brewery,
        "cafe": .cafe,
        "campground": .campground,
        "carRental": .carRental,
        "castle": .castle,
        "commercialVehicleDealership": .commercialVehicleDealership,
        "conventionCenter": .conventionCenter,
        "distillery": .distillery,
        "evCharger": .evCharger,
        "fairground": .fairground,
        "fireStation": .fireStation,
        "fishing": .fishing,
        "fitnessCenter": .fitnessCenter,
        "foodMarket": .foodMarket,
        "fortress": .fortress,
        "gasStation": .gasStation,
        "golf": .golf,
        "goKart": .goKart,
        "hiking": .hiking,
        "hospital": .hospital,
        "hotel": .hotel,
        "informationBooth": .informationBooth,
        "kayaking": .kayaking,
        "landmark": .landmark,
        "laundry": .laundry,
        "library": .library,
        "mailbox": .mailbox,
        "marina": .marina,
        "miniGolf": .miniGolf,
        "motorbikeDealership": .motorbikeDealership,
        "movieTheater": .movieTheater,
        "museum": .museum,
        "musicVenue": .musicVenue,
        "nationalMonument": .nationalMonument,
        "nationalPark": .nationalPark,
        "nightlife": .nightlife,
        "park": .park,
        "parking": .parking,
        "pharmacy": .pharmacy,
        "picnicArea": .picnicArea,
        "planetarium": .planetarium,
        "police": .police,
        "postOffice": .postOffice,
        "publicTransport": .publicTransport,
        "rangerStation": .rangerStation,
        "restArea": .restArea,
        "restaurant": .restaurant,
        "restroom": .restroom,
        "rockClimbing": .rockClimbing,
        "rvPark": .rvPark,
        "scenicView": .scenicView,
        "school": .school,
        "skatePark": .skatePark,
        "skating": .skating,
        "skiing": .skiing,
        "soccer": .soccer,
        "spa": .spa,
        "stadium": .stadium,
        "store": .store,
        "surfing": .surfing,
        "swimming": .swimming,
        "tennis": .tennis,
        "theater": .theater,
        "ticketOffice": .ticketOffice,
        "university": .university,
        "visitorCenter": .visitorCenter,
        "winery": .winery,
        "volleyball": .volleyball,
        "zoo": .zoo
    ]
}

/// Isolates cancellation of non-Sendable MapKit requests to the same actor that
/// created and executes them, while Swift's onCancel hook remains nonisolated.
@MainActor
final class HanlinAppleMapRequestCancellation {
    private let action: @MainActor () -> Void
    init(_ action: @escaping @MainActor () -> Void) { self.action = action }
    nonisolated func cancel() { Task { @MainActor [self] in action() } }
}
#endif
