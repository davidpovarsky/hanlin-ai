import Foundation

extension HanlinAppleCapabilityCatalog {
    static var locationOperations: [HanlinAppleCapabilityDescriptor] {
        let location = object([
            "latitude": number, "longitude": number, "altitude": number, "horizontalAccuracy": number,
            "timestamp": ["type": "string", "format": "date-time"],
            "verticalAccuracy": number, "speed": number, "speedAccuracy": number,
            "course": number, "courseAccuracy": number
        ], required: ["latitude", "longitude", "altitude", "horizontalAccuracy", "timestamp"])
        let placemark = object(["location": location, "timeZoneIdentifier": string, "name": string,
                                "locality": string, "isoCountryCode": string, "country": string], required: ["location"])
        let authorization = object([
            "authorizationStatus": ["type": "string", "enum": ["notDetermined", "restricted", "denied", "authorizedAlways", "authorizedWhenInUse", "unknown"]],
            "accuracyAuthorization": ["type": "string", "enum": ["full", "reduced", "unknown"]],
            "locationServicesEnabled": boolean, "granted": boolean
        ], required: ["authorizationStatus", "accuracyAuthorization", "locationServicesEnabled", "granted"])
        let response = object([
            "operation": string, "authorization": authorization, "location": location,
            "placemarks": ["type": "array", "items": placemark], "distanceMeters": number
        ], required: ["operation", "placemarks"])
        let properties: [String: Any] = [
            "address": ["type": "string", "minLength": 1], "localeIdentifier": ["type": "string", "minLength": 1],
            "coordinate": coordinateSchema, "destination": coordinateSchema,
            "forceRequest": ["type": "boolean", "default": false],
            "maximumAgeSeconds": ["type": "number", "minimum": 0, "default": 30,
                                  "description": "Maximum location sample age. Zero requires a live sample timestamped after this request began."],
            "maximumHorizontalAccuracyMeters": ["type": "number", "minimum": 0],
            "configuration": ["type": "string", "enum": HanlinAppleLocationConfiguration.allCases.map(\.rawValue), "default": "default"],
            "purposeKey": ["type": "string", "minLength": 1,
                           "description": "An existing key in the host NSLocationTemporaryUsageDescriptionDictionary."]
        ]
        let specs: [(HanlinLocationOperation, String, String, [String], Bool)] = [
            (.authorizationStatus, "Read location authorization and accuracy status", "בדיקת הרשאת מיקום ודיוק", [], false),
            (.requestAccess, "Request and observe location authorization", "בקשת הרשאת מיקום והמתנה לתוצאת המערכת", [], true),
            (.requestFullAccuracy, "Request temporary precise location", "בקשת דיוק מיקום זמני", ["purposeKey"], true),
            (.currentLocation, "Read a location satisfying caller freshness and accuracy", "קבלת מיקום לפי דרישות העדכניות והדיוק", [], true),
            (.geocodeAddress, "Resolve an address using native MapKit geocoding", "המרת כתובת למיקום באמצעות MapKit", ["address"], false),
            (.reverseGeocode, "Resolve coordinates to native place information", "המרת קואורדינטות לפרטי מקום", ["coordinate"], false),
            (.distance, "Measure straight-line distance in meters", "מדידת מרחק אווירי במטרים", ["coordinate", "destination"], false)
        ]
        return specs.map { operation, english, hebrew, required, permission in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var record = descriptor(
                operationID: "location." + operation.rawValue, family: "location",
                framework: operation == .geocodeAddress || operation == .reverseGeocode ? "MapKit" : "CoreLocation",
                english: english, hebrew: hebrew, request: object(request, required: ["operation"] + required),
                response: response,
                swiftSymbol: "HanlinAppleLocationService.execute(_: HanlinLocationOperationRequest) async throws -> HanlinLocationOperationResult",
                sourceFile: "HanlinAppleLocationService.swift",
                sideEffect: operation == .requestAccess || operation == .requestFullAccuracy ? "requestPermission" : "read",
                usageDescriptions: permission ? ["NSLocationWhenInUseUsageDescription"] : [],
                requiresPermission: permission,
                limitations: [
                    "Authorization requests return the observed system outcome, never merely that a prompt was submitted.",
                    "When-in-use location requires a permitted system execution context; denied/background-ineligible contexts fail explicitly.",
                    "Caller accuracy and freshness are acceptance constraints, not a promise that hardware will achieve them; the caller can cancel.",
                    "Live configurations map to the installed public Core Location API, including maritime on iOS27.",
                    "Distance is the native straight-line CLLocation distance, not road or transit distance.",
                    "Geocoding returns every native result without the old 32-item product cap."
                ]
            )
            record.requiresForeground = operation == .requestAccess || operation == .requestFullAccuracy
            if operation == .requestFullAccuracy { record.usageDescriptions.append("NSLocationTemporaryUsageDescriptionDictionary") }
            record.presentation = [
                "activity": "location",
                "result": operation == .currentLocation || operation == .geocodeAddress || operation == .reverseGeocode ? "map" : "information",
                "composer": operation == .currentLocation ? "accuracy; duration" : "coordinates; address; locale",
                "open": "coordinates can be passed to maps.map_url"
            ]
            record.documentationURLs = [
                "https://developer.apple.com/documentation/corelocation/cllocationupdate",
                "https://developer.apple.com/documentation/corelocation/clservicesession",
                "https://developer.apple.com/documentation/mapkit/mkgeocodingrequest"
            ]
            return record
        }
    }
}
