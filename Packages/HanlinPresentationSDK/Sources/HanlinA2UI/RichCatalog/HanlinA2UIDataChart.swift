#if canImport(SwiftUI) && canImport(Charts)
import A2UICore
import A2UIJSON
import A2UISwiftUI
import HanlinLocalization
import HanlinPresentationKit
import HanlinRichUI
import OrderedJSON
import SwiftUI

/// Reads the original resolved Node without evaluating expressions or replacing
/// its data model. Every point keeps the original source-array position.
@MainActor
struct HanlinA2UIDataChartContent {
    let nodeIdentity: ObjectIdentifier
    let kind: HanlinDataChartKind
    let points: [HanlinDataChartPoint]
    let title: String
    let height: Double
    let isDonut: Bool
    let selectedId: String?
    let selectionPath: String?
    let action: ResolvedAction?

    init?(node: Node) {
        guard node.state == .resolved, node.type == "DataChart",
              let kindName = ResolvedDictionary(node.properties).string(for: "kind"),
              let kind = HanlinDataChartKind(rawValue: kindName),
              let sourcePoints = node.array(for: "points") else { return nil }
        var points: [HanlinDataChartPoint] = []
        for (sourceIndex, value) in sourcePoints.enumerated() {
            guard let point = value as? ResolvedDictionary,
                  let id = point.string(for: "id"),
                  let seriesID = point.string(for: "seriesID"),
                  let seriesLabel = point.string(for: "seriesLabel"),
                  let label = point.string(for: "label") else { return nil }
            points.append(.init(
                id: id, sourceIndex: sourceIndex, seriesID: seriesID,
                seriesLabel: seriesLabel, label: label,
                value: point.double(for: "value"), x: point.double(for: "x")))
        }
        let properties = ResolvedDictionary(node.properties)
        if properties["title"] != nil {
            guard let title = properties.string(for: "title") else { return nil }
            self.title = title
        } else {
            title = ""
        }
        if properties["height"] != nil {
            guard let height = properties.double(for: "height") else { return nil }
            self.height = height
        } else {
            height = 220
        }
        if properties["isDonut"] != nil {
            guard let isDonut = properties.bool(for: "isDonut") else { return nil }
            self.isDonut = isDonut
        } else {
            isDonut = false
        }
        if properties["selectedId"] != nil {
            guard let binding = node.dataBinding(for: "selectedId") as DataBinding<JSONValue>?,
                  case let .path(path) = binding.identity else { return nil }
            // The original SDK clears this optional selection by removing its slot.
            // Absence means no selection; malformed bound values still reject.
            switch binding.value {
            case let .string(id)?: selectedId = id
            case .null?, nil: selectedId = nil
            default: return nil
            }
            selectionPath = path
        } else {
            selectedId = nil
            selectionPath = nil
        }
        action = node.action(for: "onSelect", userActivation: true)
        guard properties["onSelect"] == nil || (action != nil && selectionPath != nil) else { return nil }
        nodeIdentity = node.identity
        self.kind = kind
        self.points = points
    }

    /// Used only by the shared chart's explicit user selection/clear path.
    /// Original model updates read the getter and never execute this setter.
    func selectionBinding(
        node: Node,
        canInteract: @escaping @MainActor () -> Bool
    ) -> Binding<String?>? {
        guard selectionPath != nil else { return nil }
        return Binding(
            get: { HanlinA2UIDataChartContent(node: node)?.selectedId },
            set: { selected in
                guard canInteract(), let current = self.currentSnapshot(in: node),
                      let binding = node.dataBinding(for: "selectedId") as DataBinding<JSONValue>?
                else { return }
                let projection = HanlinDataChartProjection(kind: current.kind, points: current.points)
                guard selected == nil || projection.point(id: selected) != nil else { return }
                let value = selected.map { JSONValue.string($0) } ?? .null
                guard (binding.value ?? .null) != value else { return }
                // The SDK setter writes its original model synchronously. The
                // original action resolves its declared context at trigger time.
                // No route, metadata or authority is derived from the point label.
                let action = node.action(for: "onSelect", userActivation: true)
                binding.set(value)
                action?()
            })
    }

    private func currentSnapshot(in node: Node) -> Self? {
        guard node.identity == nodeIdentity, let current = Self(node: node),
              current.kind == kind, current.points == points,
              current.title == title, current.height == height,
              current.isDonut == isDonut,
              current.selectionPath == selectionPath, current.action == action else { return nil }
        return current
    }
}

@MainActor
struct HanlinA2UIDataChart: View {
    let node: Node
    @Environment(\.isEnabled) private var isEnabled
    @State private var isMounted = false

    var body: some View {
        Group {
            if let content = HanlinA2UIDataChartContent(node: node) {
                HanlinDataChart(
                    kind: content.kind, points: content.points,
                    title: content.title, height: content.height, isDonut: content.isDonut,
                    selection: content.selectionBinding(node: node) { isMounted && isEnabled })
            } else {
                Text("Preview unavailable", tableName: "AgentPresentation", bundle: HanlinLocalization.bundle)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-a2ui-data-chart-unavailable")
            }
        }
        .onAppear { isMounted = true }
        .onDisappear { isMounted = false }
    }
}
#endif
