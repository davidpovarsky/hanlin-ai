import Foundation

@main struct PreparedValueProof {
    static func main() throws {
        var records = [[String: Any]]()
        for rows in [1, 6, 24] {
            let file = "expo-tree-\(rows).json"
            let raw = try Data(contentsOf: URL(fileURLWithPath: file))
            let original = try HanlinJSONValue.decodeCanonicalJSON(raw)
            let typed = try HanlinValue(jsonValue: original)
            let canonical = try typed.canonicalJSONData()
            let compressed = try (canonical as NSData).compressed(using: .zlib) as Data
            // Only locally generated, known bytes are decompressed in this proof.
            // This is not an untrusted network decoder or production wire schema.
            let unpacked = try (compressed as NSData).decompressed(using: .zlib) as Data
            guard unpacked == canonical else { throw NSError(domain:"PreparedValueProof", code:1) }
            let recovered = try HanlinValue.decodeCanonicalJSON(unpacked)
            guard try recovered.canonicalJSONData() == canonical,
                  try recovered.jsonValue().canonicalJSONData() == original.canonicalJSONData()
            else { throw NSError(domain:"PreparedValueProof",code:2) }
            let state: [String:Any] = ["codec":"zlib","tree":compressed.base64EncodedString()]
            let stateBytes = try JSONSerialization.data(withJSONObject:state, options:[.sortedKeys,.withoutEscapingSlashes]).count
            records.append(["rows":rows,"rawFileBytes":raw.count,"typedCanonicalBytes":canonical.count,"compressedBytes":compressed.count,"syntheticStateBytes":stateBytes,"exactCanonicalRoundTrip":true,"exactOriginalSemanticTree":true])
        }
        let typed: HanlinValue = .object(["text":.string("שלום"),"integer":.integer(Int64.max),"double":.number(-0.0),"data":.data(Data([0,1,2,255])),"boolean":.bool(true),"null":.null])
        let exact = try typed.canonicalJSONData()
        let packed = try (exact as NSData).compressed(using:.zlib) as Data
        let decoded = try HanlinValue.decodeCanonicalJSON(try (packed as NSData).decompressed(using:.zlib) as Data)
        guard try decoded.canonicalJSONData() == exact else { throw NSError(domain:"PreparedValueProof",code:3) }
        let report: [String:Any] = ["scope":"trusted offline actual original HanlinValue codec plus Apple NSData compression, no APNs/device/SwiftUI rendering or production integration","typedValueRoundTrip":true,"results":records]
        print(String(decoding:try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]),as:UTF8.self))
    }
}
