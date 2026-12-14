import Foundation

#if VOLTRA
// The original VoltraAttributes.ContentState's decoding path, without ActivityKit's iOS-only conformance.
private struct Wire: Decodable {
    let payload: VoltraLiveActivityPayload
    enum CodingKeys: String, CodingKey { case uiJsonData }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let b64 = try c.decode(String.self, forKey: .uiJsonData)
        payload = try VoltraLiveActivityPayload(jsonString: BrotliCompression.decompress(base64String: b64))
    }
}
#endif

@main struct Benchmark {
    static func bytes(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
    }
    static func timing(_ decode: () throws -> Bool) throws -> [String: Double] {
        for _ in 0..<100 { guard try decode() else { fatalError("warmup verification failed") } }
        var elapsed = [Double]()
        elapsed.reserveCapacity(1000)
        for _ in 0..<1000 {
            let start = DispatchTime.now().uptimeNanoseconds
            let valid = try decode()
            let end = DispatchTime.now().uptimeNanoseconds
            guard valid else { fatalError("decode verification failed") }
            elapsed.append(Double(end-start) / 1000)
        }
        elapsed.sort()
        return ["p50_us": elapsed[499], "p95_us": elapsed[949], "mean_us": elapsed.reduce(0,+)/Double(elapsed.count)]
    }
    static func main() throws {
        let fixture = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
        let cases = fixture["cases"] as! [[String: Any]]
        var results = [[String: Any]]()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let decoder = JSONDecoder()
        for c in cases {
            let state = c["state"] as! [String: Any]
            let title = state["title"] as! String
            let id = c["id"] as! String
            var variants: [(String,Data,() throws -> Bool)] = []
            #if LYKTA
            let layout = try bytes(c["lykta"]!)
            let legacy = try LyktaActivity.ContentState(title: title, layout: Array(layout))
            let compact = try legacy.encoded(for: LyktaActivity.ContentState.compactSince)
            for (name,content) in [("Lykta legacy",legacy),("Lykta compact",compact)] {
                let wire = try encoder.encode(content)
                let expected = content.fingerprint
                variants.append((name,wire,{ let decoded = try decoder.decode(LyktaActivity.ContentState.self, from: wire); return decoded.title == title && decoded.layout != nil && decoded.fingerprint == expected }))
            }
            #elseif VOLTRA
            let wire = try bytes(c["voltra"]!)
            variants.append(("Voltra",wire,{ let decoded = try decoder.decode(Wire.self, from: wire); return !decoded.payload.isUnsupportedVersion && decoded.payload.regions.count == 8 && decoded.payload.regions.values.allSatisfy { !$0.isEmpty } }))
            #else
            let wire = try bytes(state)
            let expectedRevision = (state["revision"] as! NSNumber).uint64Value
            variants.append(("Hanlin fixed",wire,{ let decoded = try decoder.decode(HanlinAgentLiveActivityAttributes.ContentState.self, from: wire); return decoded.title == title && decoded.revision == expectedRevision && decoded.layout.rawValue == id }))
            #endif
            for (name,wire,decode) in variants {
                let t = try timing(decode)
                results.append(["case":id,"engine":name,"bytes":wire.count,"iterations":1000,"warmups":100,"timings":t,"status":"PASS"])
            }
        }
        print(String(data: try JSONSerialization.data(withJSONObject: results,options:[.prettyPrinted,.sortedKeys]),encoding:.utf8)!)
    }
}
