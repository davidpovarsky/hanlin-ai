import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Apple Location operation contracts")
struct HanlinAppleLocationTests {
    @Test(arguments: [
        #"{"operation":"current_location","maximumAgeSeconds":-1}"#,
        #"{"operation":"current_location","maximumHorizontalAccuracyMeters":-1}"#,
        #"{"operation":"current_location","configuration":"invented"}"#,
        #"{"operation":"geocode_address","address":" "}"#,
        #"{"operation":"geocode_address","address":"Jerusalem","localeIdentifier":" "}"#,
        #"{"operation":"reverse_geocode","coordinate":{"latitude":32,"longitude":181}}"#,
        #"{"operation":"distance","coordinate":{"latitude":32,"longitude":35}}"#,
        #"{"operation":"request_full_accuracy","purposeKey":""}"#,
        #"{"operation":"authorization_status","forceRequest":true}"#
    ])
    func invalidRequestsFailBeforePermissionOrNetwork(json: String) {
        #expect(throws: (any Error).self) { try HanlinLocationOperationRequest.decode(json) }
    }

    @Test
    func callerConstraintsAreNotArtificiallyCapped() throws {
        let request = try HanlinLocationOperationRequest.decode(
            #"{"operation":"current_location","maximumAgeSeconds":315360000,"maximumHorizontalAccuracyMeters":1000000,"configuration":"maritime"}"#
        )
        #expect(request.maximumAgeSeconds == 315_360_000)
        #expect(request.maximumHorizontalAccuracyMeters == 1_000_000)
        #expect(request.configuration == .maritime)
        try HanlinLocationOperationRequest(operation: .currentLocation,
            maximumAgeSeconds: 0, maximumHorizontalAccuracyMeters: 0).validate()
    }

    @Test
    func locationCatalogDescribesExactlyTheOperationPayloads() throws {
        for operation in HanlinLocationOperation.allCases {
            let record = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "location." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(record.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
        }
    }

    #if os(iOS)
    @Test @MainActor
    func nativeDistanceIsSymmetricAndCancelsWithoutLocationPermission() async throws {
        let service = HanlinAppleLocationService()
        let origin = HanlinAppleCoordinate(latitude: 0, longitude: 0)
        let east = HanlinAppleCoordinate(latitude: 0, longitude: 1)
        let same = try await service.execute(.init(operation: .distance, coordinate: origin, destination: origin))
        #expect(same.distanceMeters == 0)
        let forward = try await service.execute(.init(operation: .distance, coordinate: origin, destination: east))
        let backward = try await service.execute(.init(operation: .distance, coordinate: east, destination: origin))
        let meters = try #require(forward.distanceMeters)
        #expect(meters > 110_000 && meters < 112_000)
        #expect(forward.distanceMeters == backward.distanceMeters)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .requestAccess))
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled permission request must not create a session")
        } catch is CancellationError {}
    }
    #endif
}
