import Foundation

// Offline acceptance of trusted gallery fixtures, using the exact upstream
// Swift decoder and AST. This does not launch ActivityKit or WidgetKit.
struct Fixture: Decodable {
    let widget: JSONValue
    let activity: JSONValue
    let activityCompressed: String
}
func require(_ condition: Bool, _ name: String) throws {
    guard condition else {
        throw NSError(domain: "VoltraLab", code: 1, userInfo: [NSLocalizedDescriptionKey: name])
    }
    print("PASS: \(name)")
}
func elements(_ node: VoltraNode) -> [VoltraElement] {
    switch node {
    case .element(let element):
        return [element] + (element.children.map(elements) ?? []) + element.propNodes.values.flatMap(elements)
    case .array(let nodes): return nodes.flatMap(elements)
    case .text, .empty: return []
    }
}
func textNodes(_ node: VoltraNode) -> [String] {
    switch node {
    case .element(let e): return e.children.map(textNodes) ?? []
    case .array(let nodes): return nodes.flatMap(textNodes)
    case .text(let s): return [s]
    case .empty: return []
    }
}
@main struct Probe {
    static func main() throws {
        let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let expanded = try BrotliCompression.decompress(base64String: f.activityCompressed)
        let unpacked = try JSONValue.parse(from: expanded)
        try require(unpacked == f.activity, "Apple Compression decodes original Node output losslessly")
        let payload = try VoltraLiveActivityPayload(jsonString: expanded)
        try require(!payload.isUnsupportedVersion, "original payload version is supported")
        for region in VoltraRegion.allCases {
            try require(payload.regions[region]?.contains(where: { !$0.isEmpty }) == true, "activity region: " + region.rawValue)
        }
        let roots = payload.regions[.lockScreen] ?? []
        try require(roots.flatMap(textNodes).contains("התקדמות"), "Hebrew Unicode survives native decoding")
        let chart = roots.flatMap(elements).first { $0.type == "Chart" }
        try require(chart != nil, "native AST contains Chart")
        let marks = chart?.props?["marks"]?.stringValue ?? ""
        try require(marks.contains("bar") && marks.contains("42") && marks.contains("א׳"), "chart mark data survives native decoding")
        let families = ["systemSmall","systemMedium","systemLarge","systemExtraLarge","accessoryCircular","accessoryRectangular","accessoryInline"]
        guard let root = f.widget.objectValue else { throw NSError(domain:"VoltraLab",code:2) }
        let stylesheet = root["s"]?.arrayValue?.compactMap { $0.objectValue }
        let shared = root["e"]?.arrayValue
        for family in families {
            guard let familyJSON = root[family] else { throw NSError(domain:"VoltraLab",code:3,userInfo:[NSLocalizedDescriptionKey:family]) }
            let node = VoltraNode(from: familyJSON, stylesheet: stylesheet, sharedElements: shared)
            try require(!node.isEmpty && !elements(node).isEmpty, "widget family: " + family)
        }
    }
}
