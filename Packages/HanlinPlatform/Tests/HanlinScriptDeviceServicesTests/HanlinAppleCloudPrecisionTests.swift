import Foundation
import Testing
import HanlinPlatformContracts
@testable import HanlinScriptDeviceServices

@Suite("Original CloudKit lossless cross-runtime integer contract")
struct HanlinAppleCloudPrecisionTests {
    static let nativeValues: [Int64] = [.min, -9_007_199_254_740_993, -1, 0, 1, 9_007_199_254_740_993, .max]

    @Test(arguments: nativeValues)
    func integerWireIsCanonicalAndRetainsTheNativeValue(_ integer: Int64) throws {
        let bytes = try JSONEncoder().encode(HanlinAppleCloudValue.integer(integer))
        let json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        #expect(json["kind"] as? String == "integer")
        #expect(json["value"] as? String == String(integer))
        #expect(try JSONDecoder().decode(HanlinAppleCloudValue.self, from: bytes) == .integer(integer))
        let canonical = try HanlinJSONValue.decodeCanonicalJSON(bytes, limits: .unbounded)
        let relayed = try canonical.canonicalJSONData(limits: .unbounded)
        #expect(try JSONDecoder().decode(HanlinAppleCloudValue.self, from: relayed) == .integer(integer))
    }

    @Test(arguments: [
        #"0"#, #"9223372036854775807"#, #"-9223372036854775808"#,
        #""+1""#, #""01""#, #""-0""#, #"" 1""#, #""1 ""#, #""1.0""#,
        #""9223372036854775808""#, #""-9223372036854775809""#
    ])
    func unsafeOrNoncanonicalIntegerPayloadsFailClosed(_ value: String) throws {
        let json = #"{"kind":"integer","value":\#(value)}"#
        #expect(throws: (any Error).self) {
            _ = try JSONDecoder().decode(HanlinAppleCloudValue.self, from: Data(json.utf8))
        }
    }

    @Test func originalNativeEncoderExportsTheJavaScriptAcceptanceFixture() throws {
        let bytes = try JSONEncoder().encode(Self.nativeValues.map(HanlinAppleCloudValue.integer))
        if let output = ProcessInfo.processInfo.environment["HANLIN_CLOUD_PRECISION_OUTPUT"] {
            try bytes.write(to: URL(fileURLWithPath: output), options: .atomic)
        }
        let decoded = try JSONDecoder().decode([HanlinAppleCloudValue].self, from: bytes)
        #expect(decoded == Self.nativeValues.map(HanlinAppleCloudValue.integer))
    }
}
