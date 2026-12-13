import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Native document wire compatibility")
struct HanlinAppleVisionDocumentCompatibilityTests {
    @Test
    func persistedTextWithoutLayoutRegionStillDecodes() throws {
        let legacy = Data(#"{"text":"Existing document","region":{"bounds":{"x":0.1,"y":0.2,"width":0.3,"height":0.1},"points":[]},"lines":[]}"#.utf8)
        let text = try JSONDecoder().decode(HanlinAppleVisionDocumentText.self, from: legacy)
        #expect(text.text == "Existing document" && text.layoutRegion == nil)
        #expect(text.region.bounds.x == 0.1 && text.region.bounds.width == 0.3)
        let encoded = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(text)) as? [String: Any])
        #expect(encoded["layoutRegion"] == nil)
        let schema = try #require(HanlinAppleCapabilityCatalog.visionDocumentDefinitions["HanlinAppleVisionDocumentText"] as? [String: Any])
        let required = try #require(schema["required"] as? [String])
        #expect(!required.contains("layoutRegion"))
    }
}
