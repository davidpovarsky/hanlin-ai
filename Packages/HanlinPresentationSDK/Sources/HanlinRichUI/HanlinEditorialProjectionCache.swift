#if canImport(SwiftUI) && canImport(WebKit)
import Foundation
import SwiftUI
import HanlinPresentationKit

/// A bounded view cache, not a second state store or language interpreter.
/// Keys contain the exact message, original program, catalog and state.
struct HanlinEditorialProjectionKey: Hashable {
    let part: MessageRichPart
    let values: [String: PresentationValue]
    let policy: String
    let profile: PresentationReference
    let locale: String
    let isRTL: Bool

    @MainActor static func admit(part: MessageRichPart, state: MessageOpenUIStateStore,
        configuration: OpenUIRendererConfiguration, locale: String, isRTL: Bool) -> Self? {
        guard configuration.editorialStyle, configuration.onPreviewAction == nil,
              let directory = configuration.resourceDirectory,
              let bundled = OpenUICatalogs.resourceDirectory,
              directory.standardizedFileURL == bundled.standardizedFileURL,
              part.isComplete, part.identity == state.identity,
              part.catalogVersions == [PresentationReference("openui.original", version: 1)],
              state.values.isEmpty, case .openUI(let program, .swiftui) = part.payload,
              // No state declarations, reactive expressions, or action syntax.
              !program.contains("$"), !program.contains("@"), !program.contains("Query("),
              !program.contains("Mutation("), program.utf8.count <= 128 * 1024
        else { return nil }
        return .init(part: part, values: state.values, policy: configuration.policy.bridgeValue,
            profile: state.profile.profile.reference, locale: locale, isRTL: isRTL)
    }
}

struct HanlinEditorialProjection {
    let key: HanlinEditorialProjectionKey
    let tree: PresentationValue
}

@MainActor enum HanlinEditorialProjectionCache {
    private final class Key: NSObject {
        let value: HanlinEditorialProjectionKey
        init(_ value: HanlinEditorialProjectionKey) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? Key)?.value == value }
    }
    private final class Box {
        let projection: HanlinEditorialProjection
        init(_ projection: HanlinEditorialProjection) { self.projection = projection }
    }
    private static let cache: NSCache<Key, Box> = {
        let result = NSCache<Key, Box>()
        result.countLimit = 96
        result.totalCostLimit = 12 * 1024 * 1024
        return result
    }()
    static func value(for key: HanlinEditorialProjectionKey) -> PresentationValue? {
        cache.object(forKey: Key(key))?.projection.tree
    }
    static func store(_ projection: HanlinEditorialProjection) {
        guard let data = try? JSONEncoder().encode(projection.tree), data.count <= 512 * 1024 else { return }
        cache.setObject(Box(projection), forKey: Key(projection.key), cost: data.count + 2048)
    }
    /// Refuse all controls/actions and unknown components, even if the source
    /// used an unexpected construct. Only read-only original native nodes.
    static func isInert(_ value: PresentationValue) -> Bool {
        let allowed: Set<String> = ["Stack","Card","BoldText","TextContent","Text","Image","ImageBlock",
            "Table","Col","HorizontalBarChart","Series","LineChart","BarChart","Separator","PieChart",
            "Steps","StepsItem","CardHeader","InlineHeader","Paragraph","MarkDownRenderer"]
        func inspect(_ v: PresentationValue) -> Bool {
            if let object = v.object {
                if let type = object["typeName"]?.string, !allowed.contains(type) { return false }
                if object["hasAction"] == .bool(true) || object["partial"] == .bool(true) { return false }
                return object.values.allSatisfy(inspect)
            }
            if let array = v.array { return array.allSatisfy(inspect) }
            return true
        }
        guard value.object?["typeName"]?.string != nil else { return false }
        return inspect(value)
    }
}
#endif
