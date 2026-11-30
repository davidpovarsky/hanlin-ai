import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Apple Maps native contracts")
struct HanlinAppleMapTests {
    @Test(arguments: [
        #"{"operation":"search","query":" "}"#,
        #"{"operation":"search","query":"x","regionPriority":"required"}"#,
        #"{"operation":"search","query":"x","categories":["cafe"],"excludedCategories":["bank"]}"#,
        #"{"operation":"search","query":"x","resultTypes":["invented"]}"#,
        #"{"operation":"nearby","coordinate":{"latitude":91,"longitude":0},"radiusMeters":100}"#,
        #"{"operation":"nearby","coordinate":{"latitude":0,"longitude":0},"radiusMeters":-1}"#,
        #"{"operation":"nearby","coordinate":{"latitude":0,"longitude":0},"region":{"center":{"latitude":0,"longitude":0},"latitudeDelta":1,"longitudeDelta":1}}"#,
        #"{"operation":"directions","source":{"latitude":0,"longitude":0},"destination":{"latitude":1,"longitude":1},"transport":"transit"}"#,
        #"{"operation":"eta","source":{"latitude":0,"longitude":0},"destination":{"latitude":1,"longitude":1},"departureDate":"2026-12-01T12:00:00"}"#,
        #"{"operation":"eta","source":{"latitude":0,"longitude":0},"destination":{"latitude":1,"longitude":1},"departureDate":"2026-12-01T12:00:00Z","arrivalDate":"2026-12-01T13:00:00Z"}"#,
        #"{"operation":"map_url","coordinate":{"latitude":0,"longitude":0,"ignoreMe":true}}"#,
        #"{"operation":"categories","query":"ignored fields must fail"}"#
    ])
    func invalidRequestsFailBeforeMapKitNetwork(json: String) {
        #expect(throws: (any Error).self) { try HanlinMapOperationRequest.decode(json) }
    }

    @Test
    func transitETAAndExplicitTimeZonesRemainSupported() throws {
        let request = try HanlinMapOperationRequest.decode(
            #"{"operation":"eta","source":{"latitude":31.778,"longitude":35.235},"destination":{"latitude":32.085,"longitude":34.782},"transport":"transit","departureDate":"2026-12-01T12:00:00.123+02:00"}"#
        )
        #expect(request.transport == "transit")
        #expect(request.departureDate != nil)
    }

    @Test
    func operationSchemaContainsOnlyAcceptedFields() throws {
        for operation in HanlinMapOperation.allCases {
            let record = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "maps." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(record.requestSchemaJSON.utf8)) as? [String: Any])
            let fields = try #require(schema["properties"] as? [String: Any])
            #expect(Set(fields.keys) == operation.requestKeys)
        }
    }

    #if os(iOS)
    @Test @MainActor
    func officialMapsURLsPreserveUnicodeAndRequestedTransport() throws {
        let place = HanlinMapOperationRequest(operation: .mapURL,
            coordinate: .init(latitude: 31.778, longitude: 35.235), name: "ירושלים & Old City")
        let url = try HanlinAppleMapsService.mapsURL(place)
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let values = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(parts.host == "maps.apple.com" && parts.path == "/place")
        #expect(values["name"] == "ירושלים & Old City")
        #expect(values["coordinate"] == "31.778,35.235")

        for mode in ["automobile", "walking", "cycling", "transit"] {
            let route = HanlinMapOperationRequest(operation: .mapURL,
                destination: .init(latitude: 32.085, longitude: 34.782), transport: mode)
            let routeURL = try HanlinAppleMapsService.mapsURL(route)
            let routeParts = try #require(URLComponents(url: routeURL, resolvingAgainstBaseURL: false))
            #expect(routeParts.path == "/directions")
            #expect(routeParts.queryItems?.first(where: { $0.name == "mode" })?.value == (mode == "automobile" ? "driving" : mode))
        }
    }

    @Test @MainActor
    func categoriesComeFromNativeSDKAndCancellationIsHonored() async throws {
        let service = HanlinAppleMapsService()
        let result = try await service.execute(.init(operation: .categories))
        #expect(Set(result.categories.map(\.name)).contains("airportTerminal"))
        #expect(Set(result.categories.map(\.name)).contains("evCharger"))
        #expect(result.categories.allSatisfy { !$0.rawValue.isEmpty })
        #expect(Set(result.categories.map(\.name)).count == result.categories.count)

        let cancelled = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .categories))
        }
        do {
            _ = try await cancelled.value
            Issue.record("A cancelled invocation must not execute")
        } catch is CancellationError {
            // Expected before any operation is performed.
        }
    }
    #endif
}
