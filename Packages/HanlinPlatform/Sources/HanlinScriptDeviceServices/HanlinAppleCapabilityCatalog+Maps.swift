import Foundation

extension HanlinAppleCapabilityCatalog {
    static var coordinateSchema: [String: Any] {
        object(["latitude": ["type": "number", "minimum": -90, "maximum": 90],
                "longitude": ["type": "number", "minimum": -180, "maximum": 180]],
               required: ["latitude", "longitude"])
    }

    static var mapOperations: [HanlinAppleCapabilityDescriptor] {
        let coordinate = coordinateSchema
        let geometry: [String: Any] = ["type": "array", "items": coordinate]
        let timestamp: [String: Any] = ["type": "string", "format": "date-time"]
        let region = object(["center": coordinate,
                             "latitudeDelta": ["type": "number", "exclusiveMinimum": 0, "maximum": 180],
                             "longitudeDelta": ["type": "number", "exclusiveMinimum": 0, "maximum": 360]],
                            required: ["center", "latitudeDelta", "longitudeDelta"])
        let properties: [String: Any] = [
            "query": ["type": "string", "minLength": 1], "coordinate": coordinate, "region": region,
            "radiusMeters": ["type": "number", "exclusiveMinimum": 0,
                             "description": "Must not exceed MapKit's current maxRadius; native service reports that real system value."],
            "categories": ["type": "array", "items": string,
                           "description": "Names or Apple raw values from maps.categories; mutually exclusive with excludedCategories."],
            "excludedCategories": ["type": "array", "items": string],
            "resultTypes": ["type": "array", "items": ["type": "string", "enum": ["address", "pointOfInterest", "physicalFeature"]]],
            "regionPriority": ["type": "string", "enum": ["default", "required"]],
            "source": coordinate, "destination": coordinate,
            "transport": ["type": "string", "enum": ["automobile", "walking", "cycling", "transit", "any"]],
            "alternateRoutes": ["type": "boolean", "default": false],
            "departureDate": timestamp, "arrivalDate": timestamp, "avoidTolls": boolean, "avoidHighways": boolean,
            "includeGeometry": ["type": "boolean", "default": false], "name": string
        ]
        let item = object([
            "identifier": string, "name": string, "coordinate": coordinate, "phoneNumber": string,
            "url": ["type": "string", "format": "uri"], "timeZoneIdentifier": string, "category": string,
            "address": string, "city": string, "country": string, "countryCode": string,
            "mapURL": ["type": "string", "format": "uri"]
        ], required: ["coordinate", "mapURL"])
        let step = object(["instructions": string, "notice": string, "distanceMeters": number,
                           "transport": string, "geometry": geometry],
                          required: ["instructions", "distanceMeters", "transport"])
        let route = object([
            "name": string, "distanceMeters": number, "expectedTravelTimeSeconds": number, "transport": string,
            "hasTolls": boolean, "hasHighways": boolean, "advisoryNotices": ["type": "array", "items": string],
            "steps": ["type": "array", "items": step], "geometry": geometry
        ], required: ["name", "distanceMeters", "expectedTravelTimeSeconds", "transport", "hasTolls", "hasHighways", "advisoryNotices", "steps"])
        let eta = object(["distanceMeters": number, "expectedTravelTimeSeconds": number,
                          "expectedArrivalDate": timestamp, "expectedDepartureDate": timestamp, "transport": string],
                         required: ["distanceMeters", "expectedTravelTimeSeconds", "expectedArrivalDate", "expectedDepartureDate", "transport"])
        let response = object([
            "operation": string, "items": ["type": "array", "items": item], "routes": ["type": "array", "items": route],
            "eta": eta, "categories": ["type": "array", "items": object(["name": string, "rawValue": string], required: ["name", "rawValue"])],
            "mapURL": ["type": "string", "format": "uri"]
        ], required: ["operation", "items", "routes", "categories"])
        let specs: [(HanlinMapOperation, String, String, [String], String)] = [
            (.search, "Search Apple Maps places and addresses", "חיפוש מקומות וכתובות במפות Apple", ["query"], "places"),
            (.nearby, "Search nearby points of interest", "חיפוש נקודות עניין בקרבת מקום", [], "places"),
            (.directions, "Calculate routes with steps and optional geometry", "חישוב מסלולים עם הוראות וגאומטריה לבחירה", ["source", "destination"], "routes"),
            (.eta, "Calculate travel time and expected arrival", "חישוב זמן נסיעה ושעת הגעה צפויה", ["source", "destination"], "arrival"),
            (.categories, "Discover all installed public MapKit POI categories", "גילוי כל קטגוריות נקודות העניין הציבוריות ב־MapKit", [], "information"),
            (.mapURL, "Create an official Apple Maps place or directions link", "יצירת קישור רשמי למקום או למסלול ב־Apple Maps", [], "openLink")
        ]
        return specs.map { operation, english, hebrew, required, presentation in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            if operation == .directions {
                request["transport"] = ["type": "string", "enum": ["automobile", "walking", "cycling", "any"]]
            }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var record = descriptor(
                operationID: "maps." + operation.rawValue, family: "maps", framework: "MapKit",
                english: english, hebrew: hebrew, request: object(request, required: ["operation"] + required),
                response: response,
                swiftSymbol: "HanlinAppleMapsService.execute(_: HanlinMapOperationRequest) async throws -> HanlinMapOperationResult",
                sourceFile: "HanlinAppleMapsService.swift",
                limitations: [
                    "Network operations propagate MapKit service errors and throttling; no fabricated results or arbitrary result ceiling.",
                    "Transit is supported for ETA and native Maps links; MKDirections does not return transit route geometry.",
                    "POI radius is bounded by Apple's published maxRadius; every returned public category is from the installed iOS27 SDK.",
                    "Maps links use Apple's unified place/directions URL format, including cycling mode.",
                    "Directions data is for the route the user requested; this API does not implement continuous turn-by-turn navigation."
                ]
            )
            record.presentation = ["activity": "maps", "result": presentation,
                                   "composer": operation == .directions || operation == .eta ? "coordinates; transport; dateTime" : "query; region",
                                   "open": "mapURL opens Apple Maps or its supported web fallback"]
            record.documentationURLs = [
                "https://developer.apple.com/documentation/mapkit/mklocalsearch",
                "https://developer.apple.com/documentation/mapkit/mkdirections",
                "https://developer.apple.com/documentation/mapkit/unified-map-urls"
            ]
            if operation == .categories || operation == .mapURL {
                record.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
                record.presentation["composer"] = operation == .categories ? "notRequired" : "coordinates; transport"
            }
            return record
        }
    }
}
