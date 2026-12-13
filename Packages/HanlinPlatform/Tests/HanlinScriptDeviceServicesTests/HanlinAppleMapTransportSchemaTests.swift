import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Apple Maps transport schema coherence")
struct HanlinAppleMapTransportSchemaTests {
    @Test(arguments: [HanlinMapOperation.directions, .eta, .mapURL])
    func advertisedTravelModesProduceValidPublicRequests(operation: HanlinMapOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(
            for: "maps." + operation.rawValue
        ))
        let schema = try #require(
            try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any]
        )
        let properties = try #require(schema["properties"] as? [String: Any])
        let transport = try #require(properties["transport"] as? [String: Any])
        let modes = try #require(transport["enum"] as? [String])
        let expectedModes: Set<String> = operation == .directions
            ? ["automobile", "walking", "cycling", "any"]
            : ["automobile", "walking", "cycling", "transit", "any"]
        #expect(Set(modes) == expectedModes)

        for mode in modes {
            let request = HanlinMapOperationRequest(
                operation: operation,
                source: .init(latitude: 31.778, longitude: 35.235),
                destination: .init(latitude: 32.085, longitude: 34.782),
                transport: mode
            )
            let encoded = try JSONEncoder().encode(request)
            let decoded = try HanlinMapOperationRequest.decode(
                String(decoding: encoded, as: UTF8.self)
            )
            #expect(decoded.operation == operation)
            #expect(decoded.transport == mode)
        }
    }
}
