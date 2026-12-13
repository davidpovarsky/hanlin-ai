#if os(iOS)
import CoreLocation
import Foundation
import MapKit

@MainActor
public final class HanlinAppleLocationService {
    private let manager: CLLocationManager

    public init(manager: CLLocationManager = .init()) { self.manager = manager }

    public func execute(_ request: HanlinLocationOperationRequest) async throws -> HanlinLocationOperationResult {
        try await execute(request, inputBudget: .standard)
    }

    public func execute(_ request: HanlinLocationOperationRequest,
                        inputBudget: HanlinAppleLocationInputBudget) async throws -> HanlinLocationOperationResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        var result = HanlinLocationOperationResult(operation: request.operation)
        switch request.operation {
        case .authorizationStatus: result.authorization = authorizationStatus()
        case .requestAccess: result.authorization = try await requestAccess()
        case .requestFullAccuracy:
            guard let key = request.purposeKey else { throw HanlinAppleDeviceServiceError.invalidRequest("accuracy_purpose") }
            result.authorization = try await requestFullAccuracy(purposeKey: key, inputBudget: inputBudget)
        case .currentLocation:
            result.location = try await currentLocation(
                forceRequest: request.forceRequest ?? false,
                maximumAgeSeconds: request.maximumAgeSeconds ?? 30,
                maximumHorizontalAccuracyMeters: request.maximumHorizontalAccuracyMeters,
                configuration: request.configuration ?? .default, inputBudget: inputBudget
            )
            result.authorization = authorizationStatus()
        case .geocodeAddress:
            result.placemarks = try await geocodeAddress(request.address ?? "", localeIdentifier: request.localeIdentifier,
                                                       inputBudget: inputBudget)
        case .reverseGeocode:
            guard let coordinate = request.coordinate else { throw HanlinAppleDeviceServiceError.invalidRequest("coordinate") }
            result.placemarks = try await reverseGeocode(latitude: coordinate.latitude, longitude: coordinate.longitude,
                                                       localeIdentifier: request.localeIdentifier, inputBudget: inputBudget)
        case .distance:
            guard let source = request.coordinate, let destination = request.destination else {
                throw HanlinAppleDeviceServiceError.invalidRequest("distance_endpoints")
            }
            result.distanceMeters = Self.distance(from: source, to: destination)
        }
        return result
    }

    /// No prompt or session is created while observing status.
    public func authorizationStatus() -> HanlinAppleLocationAuthorization {
        let status: String
        switch manager.authorizationStatus {
        case .notDetermined: status = "notDetermined"
        case .restricted: status = "restricted"
        case .denied: status = "denied"
        case .authorizedAlways: status = "authorizedAlways"
        case .authorizedWhenInUse: status = "authorizedWhenInUse"
        @unknown default: status = "unknown"
        }
        let accuracy: String
        switch manager.accuracyAuthorization {
        case .fullAccuracy: accuracy = "full"
        case .reducedAccuracy: accuracy = "reduced"
        @unknown default: accuracy = "unknown"
        }
        let enabled = CLLocationManager.locationServicesEnabled()
        return .init(authorizationStatus: status, accuracyAuthorization: accuracy,
                     locationServicesEnabled: enabled,
                     granted: enabled && (status == "authorizedAlways" || status == "authorizedWhenInUse"))
    }

    /// Waits for the real authorization outcome instead of treating prompt
    /// submission as permission. Each request owns and invalidates its session.
    public func requestAccess() async throws -> HanlinAppleLocationAuthorization {
        try Task.checkCancellation()
        let state = authorizationStatus()
        if state.authorizationStatus != "notDetermined" { return state }
        try requireWhenInUseDescription()
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        return try await withTaskCancellationHandler {
            for try await diagnostic in session.diagnostics {
                try Task.checkCancellation()
                if diagnostic.insufficientlyInUse {
                    throw HanlinAppleDeviceServiceError.invalidRequest("location_authorization_requires_foreground")
                }
                let current = authorizationStatus()
                if !diagnostic.authorizationRequestInProgress,
                   current.authorizationStatus != "notDetermined" { return current }
                if diagnostic.authorizationDeniedGlobally || diagnostic.authorizationRestricted {
                    return current
                }
            }
            try Task.checkCancellation()
            throw HanlinAppleDeviceServiceError.noData(.location)
        } onCancel: { session.invalidate() }
    }

    public func requestFullAccuracy(purposeKey: String) async throws -> HanlinAppleLocationAuthorization {
        try await requestFullAccuracy(purposeKey: purposeKey, inputBudget: .standard)
    }

    public func requestFullAccuracy(purposeKey: String,
                                    inputBudget: HanlinAppleLocationInputBudget) async throws -> HanlinAppleLocationAuthorization {
        try Task.checkCancellation()
        try HanlinLocationOperationRequest(operation: .requestFullAccuracy, purposeKey: purposeKey)
            .validate(inputBudget: inputBudget)
        guard let descriptions = Bundle.main.object(forInfoDictionaryKey: "NSLocationTemporaryUsageDescriptionDictionary") as? [String: String],
              let description = descriptions[purposeKey], !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAppleDeviceServiceError.invalidRequest("missing_location_temporary_accuracy_usage_description")
        }
        let permission = try await requestAccess()
        guard permission.granted else { throw HanlinAppleDeviceServiceError.denied(.location) }
        try Task.checkCancellation()
        try await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: purposeKey)
        // The native completion may represent a denied accuracy upgrade.
        // Preserve the observed full/reduced value instead of assuming success.
        return authorizationStatus()
    }

    public func setAccuracy(_ accuracy: String) throws {
        manager.desiredAccuracy = switch accuracy {
        case "best": kCLLocationAccuracyBest
        case "tenMeters": kCLLocationAccuracyNearestTenMeters
        case "hundredMeters": kCLLocationAccuracyHundredMeters
        case "kilometer": kCLLocationAccuracyKilometer
        case "threeKilometers": kCLLocationAccuracyThreeKilometers
        case "bestForNavigation": kCLLocationAccuracyBestForNavigation
        case "reduced": kCLLocationAccuracyReduced
        default: throw HanlinAppleDeviceServiceError.invalidRequest("Invalid Location accuracy.")
        }
    }

    public func currentLocation(
        forceRequest: Bool = false,
        maximumAgeSeconds: Double? = nil,
        maximumHorizontalAccuracyMeters: Double? = nil,
        configuration: HanlinAppleLocationConfiguration = .default
    ) async throws -> HanlinScriptLocationValue {
        try await currentLocation(forceRequest: forceRequest, maximumAgeSeconds: maximumAgeSeconds,
            maximumHorizontalAccuracyMeters: maximumHorizontalAccuracyMeters, configuration: configuration,
            inputBudget: .standard)
    }

    public func currentLocation(
        forceRequest: Bool = false,
        maximumAgeSeconds: Double? = nil,
        maximumHorizontalAccuracyMeters: Double? = nil,
        configuration: HanlinAppleLocationConfiguration = .default,
        inputBudget: HanlinAppleLocationInputBudget
    ) async throws -> HanlinScriptLocationValue {
        try Task.checkCancellation()
        try HanlinLocationOperationRequest(operation: .currentLocation,
            forceRequest: forceRequest, maximumAgeSeconds: maximumAgeSeconds,
            maximumHorizontalAccuracyMeters: maximumHorizontalAccuracyMeters, configuration: configuration)
            .validate(inputBudget: inputBudget)
        let state = authorizationStatus()
        guard state.locationServicesEnabled,
              !["denied", "restricted"].contains(state.authorizationStatus) else {
            throw HanlinAppleDeviceServiceError.denied(.location)
        }
        let startedAt = Date()
        // CLLocationUpdate chooses power/accuracy policy from its live
        // configuration. A positive legacy desiredAccuracy is additionally
        // enforced as a result quality threshold; it is never falsely reported
        // as a guaranteed hardware setting.
        let threshold = maximumHorizontalAccuracyMeters ?? (manager.desiredAccuracy > 0 ? manager.desiredAccuracy : nil)
        func acceptable(_ value: CLLocation, cached: Bool) -> Bool {
            guard value.horizontalAccuracy >= 0 else { return false }
            if let threshold, value.horizontalAccuracy > threshold { return false }
            if let age = maximumAgeSeconds {
                if age == 0 { return !cached && value.timestamp >= startedAt }
                if Date().timeIntervalSince(value.timestamp) > age { return false }
            }
            return true
        }
        if !forceRequest, state.granted, let cached = manager.location, acceptable(cached, cached: true) {
            return Self.value(cached)
        }
        try requireWhenInUseDescription()
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        return try await withTaskCancellationHandler {
            for try await update in CLLocationUpdate.liveUpdates(Self.configuration(configuration)) {
                try Task.checkCancellation()
                if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
                    throw HanlinAppleDeviceServiceError.denied(.location)
                }
                if update.insufficientlyInUse || update.serviceSessionRequired {
                    throw HanlinAppleDeviceServiceError.invalidRequest("location_execution_context_unavailable")
                }
                if let location = update.location, acceptable(location, cached: false) {
                    return Self.value(location)
                }
            }
            try Task.checkCancellation()
            throw HanlinAppleDeviceServiceError.noData(.location)
        } onCancel: { session.invalidate() }
    }

    public func geocodeAddress(_ address: String, localeIdentifier: String? = nil) async throws -> [HanlinScriptPlacemarkValue] {
        try await geocodeAddress(address, localeIdentifier: localeIdentifier, inputBudget: .standard)
    }

    public func geocodeAddress(_ address: String, localeIdentifier: String? = nil,
                               inputBudget: HanlinAppleLocationInputBudget) async throws -> [HanlinScriptPlacemarkValue] {
        try Task.checkCancellation()
        try HanlinLocationOperationRequest(operation: .geocodeAddress, address: address, localeIdentifier: localeIdentifier)
            .validate(inputBudget: inputBudget)
        guard let request = MKGeocodingRequest(addressString: address) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("Invalid geocoding address.")
        }
        request.preferredLocale = localeIdentifier.map(Locale.init(identifier:))
        let cancellation = HanlinAppleMapRequestCancellation { request.cancel() }
        let items = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await request.mapItems
        } onCancel: { cancellation.cancel() }
        try Task.checkCancellation()
        return Self.placemarks(items)
    }

    public func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String? = nil) async throws -> [HanlinScriptPlacemarkValue] {
        try await reverseGeocode(latitude: latitude, longitude: longitude,
            localeIdentifier: localeIdentifier, inputBudget: .standard)
    }

    public func reverseGeocode(latitude: Double, longitude: Double, localeIdentifier: String? = nil,
                               inputBudget: HanlinAppleLocationInputBudget) async throws -> [HanlinScriptPlacemarkValue] {
        try Task.checkCancellation()
        let coordinate = HanlinAppleCoordinate(latitude: latitude, longitude: longitude)
        try HanlinLocationOperationRequest(operation: .reverseGeocode,
            localeIdentifier: localeIdentifier, coordinate: coordinate).validate(inputBudget: inputBudget)
        guard let request = MKReverseGeocodingRequest(location: .init(latitude: latitude, longitude: longitude)) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("Invalid reverse-geocoding coordinate.")
        }
        request.preferredLocale = localeIdentifier.map(Locale.init(identifier:))
        let cancellation = HanlinAppleMapRequestCancellation { request.cancel() }
        let items = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await request.mapItems
        } onCancel: { cancellation.cancel() }
        try Task.checkCancellation()
        return Self.placemarks(items)
    }

    private func requireWhenInUseDescription() throws {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAppleDeviceServiceError.invalidRequest("missing_location_when_in_use_usage_description")
        }
    }

    private static func configuration(_ value: HanlinAppleLocationConfiguration) -> CLLocationUpdate.LiveConfiguration {
        switch value {
        case .default: .default
        case .automotiveNavigation: .automotiveNavigation
        case .otherNavigation: .otherNavigation
        case .fitness: .fitness
        case .airborne: .airborne
        case .maritime: .maritime
        }
    }

    private static func distance(from start: HanlinAppleCoordinate, to end: HanlinAppleCoordinate) -> Double {
        CLLocation(latitude: start.latitude, longitude: start.longitude)
            .distance(from: .init(latitude: end.latitude, longitude: end.longitude))
    }

    private static func placemarks(_ items: [MKMapItem]) -> [HanlinScriptPlacemarkValue] {
        items.map { item in
            let representations = item.addressRepresentations
            return .init(location: Self.value(item.location), timeZoneIdentifier: item.timeZone?.identifier,
                         name: item.name, locality: representations?.cityName,
                         isoCountryCode: representations?.region?.identifier, country: representations?.regionName)
        }
    }

    private static func value(_ location: CLLocation) -> HanlinScriptLocationValue {
        .init(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
              altitude: location.altitude, horizontalAccuracy: location.horizontalAccuracy, timestamp: location.timestamp,
              verticalAccuracy: location.verticalAccuracy >= 0 ? location.verticalAccuracy : nil,
              speed: location.speed >= 0 ? location.speed : nil,
              speedAccuracy: location.speedAccuracy >= 0 ? location.speedAccuracy : nil,
              course: location.course >= 0 ? location.course : nil,
              courseAccuracy: location.courseAccuracy >= 0 ? location.courseAccuracy : nil)
    }
}
#endif
