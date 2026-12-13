#if canImport(SwiftUI) && canImport(MapKit)
import A2UICore
import A2UIJSON
import A2UISwiftUI
import HanlinLocalization
import HanlinPresentationKit
import HanlinRichUI
import OrderedJSON
import SwiftUI

/// Strict projection of the original resolved Node into the one shared Map.
/// It does not evaluate expressions, resolve providers or dispatch actions.
@MainActor
struct HanlinA2UIMapContent {
    let nodeIdentity: ObjectIdentifier
    let map: HanlinMapContent
    let height: Double
    let imageStyle: Bool
    let selectedId: String?
    let selectionPath: String?

    init?(node: Node) {
        guard node.state == .resolved, node.type == "Map",
              let sourcePoints = node.array(for: "points") else { return nil }
        do {
            var points: [HanlinMapPoint] = []
            for (sourceIndex, value) in sourcePoints.enumerated() {
                guard let point = value as? ResolvedDictionary,
                      let id = point.string(for: "id"),
                      let name = point.string(for: "name") else { return nil }
                points.append(.init(id: id, sourceIndex: sourceIndex, name: name,
                                    coordinate: try Self.coordinate(point)))
            }
            let properties = ResolvedDictionary(node.properties)
            var routes: [HanlinMapRoute] = []
            if properties["routes"] != nil {
                guard let sourceRoutes = node.array(for: "routes") else { return nil }
                for (sourceIndex, value) in sourceRoutes.enumerated() {
                    guard let route = value as? ResolvedDictionary,
                          let id = route.string(for: "id") else { return nil }
                    let geometry: [HanlinMapCoordinate]?
                    if let source = route["geometry"], !Self.isNull(source) {
                        guard let vertices = source as? ResolvedArray else { return nil }
                        geometry = try vertices.elements.map { vertex in
                            guard let coordinate = vertex as? ResolvedDictionary else {
                                throw InvalidSource.value
                            }
                            return try Self.coordinate(coordinate)
                        }
                    } else {
                        geometry = nil
                    }
                    routes.append(.init(id: id, sourceIndex: sourceIndex,
                        name: try Self.optionalString(route, key: "name"),
                        distance: try Self.optionalNumber(route, key: "distance"),
                        expectedTravelTime: try Self.optionalNumber(route, key: "expectedTravelTime"),
                        geometry: geometry))
                }
            }
            map = try .init(points: points, routes: routes)
            if properties["height"] != nil {
                guard let height = properties.double(for: "height"),
                      height.isFinite, HanlinMapCatalog.supportedHeight.contains(height) else { return nil }
                self.height = height
            } else {
                height = HanlinMapCatalog.defaultHeight
            }
            if properties["imageStyle"] != nil {
                guard let imageStyle = properties.bool(for: "imageStyle") else { return nil }
                self.imageStyle = imageStyle
            } else {
                imageStyle = false
            }
            if properties["selectedId"] != nil {
                guard let binding = node.dataBinding(for: "selectedId") as DataBinding<JSONValue>?,
                      case let .path(path) = binding.identity else { return nil }
                // The original SDK clears a bound value by removing its slot.
                // Only this optional selection treats that absence as cleared;
                // coordinates and route values retain their strict typed reads.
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
            nodeIdentity = node.identity
        } catch {
            return nil
        }
    }

    /// Native selection and source cleanup write only the original local model.
    /// An explicit sibling Button remains the original action/approval boundary.
    func selectionBinding(
        node: Node,
        canInteract: @escaping @MainActor () -> Bool
    ) -> Binding<String?>? {
        guard selectionPath != nil else { return nil }
        return Binding(
            get: { HanlinA2UIMapContent(node: node)?.selectedId },
            set: { selected in
                guard canInteract(), let current = self.currentSnapshot(in: node),
                      selected == nil || current.map.points.contains(where: { $0.id == selected }),
                      let binding = node.dataBinding(for: "selectedId") as DataBinding<JSONValue>?
                else { return }
                let value = selected.map { JSONValue.string($0) } ?? .null
                guard (binding.value ?? .null) != value else { return }
                binding.set(value)
            })
    }

    private func currentSnapshot(in node: Node) -> Self? {
        guard node.identity == nodeIdentity, let current = Self(node: node),
              current.map == map, current.height == height,
              current.imageStyle == imageStyle, current.selectionPath == selectionPath else { return nil }
        return current
    }

    private enum InvalidSource: Error { case value }

    private static func coordinate(_ value: ResolvedDictionary) throws -> HanlinMapCoordinate {
        guard let latitude = value.double(for: "latitude"),
              let longitude = value.double(for: "longitude") else { throw InvalidSource.value }
        return try .init(latitude: latitude, longitude: longitude)
    }

    /// Typed reads from original resolved storage distinguish absent/null from
    /// an unresolved binding or a wrong type. This does not evaluate a binding.
    private static func isNull(_ value: any Resolved) -> Bool {
        if let value = value as? JSONValue { return value == .null }
        if let binding = value as? DataBinding<JSONValue> { return binding.value == .null }
        return false
    }

    private static func optionalNumber(_ value: ResolvedDictionary, key: String) throws -> Double? {
        guard let stored = value[key] else { return nil }
        if isNull(stored) { return nil }
        guard let number = value.double(for: key), number.isFinite, number >= 0 else {
            throw InvalidSource.value
        }
        return number
    }

    private static func optionalString(_ value: ResolvedDictionary, key: String) throws -> String? {
        guard let stored = value[key] else { return nil }
        if isNull(stored) { return nil }
        guard let string = value.string(for: key) else { throw InvalidSource.value }
        return string
    }
}

@MainActor
struct HanlinA2UIMap: View {
    let node: Node
    @Environment(\.isEnabled) private var isEnabled
    @State private var mountID: UUID?

    var body: some View {
        let capturedMountID = mountID
        Group {
            if let content = HanlinA2UIMapContent(node: node) {
                Group {
                    if let selection = content.selectionBinding(node: node, canInteract: {
                        capturedMountID != nil && mountID == capturedMountID && isEnabled
                    }) {
                        HanlinMapView(content: content.map, selectedPointID: selection,
                                      imageStyle: content.imageStyle)
                    } else {
                        HanlinMapView(content: content.map, imageStyle: content.imageStyle)
                    }
                }
                .frame(height: content.height)
            } else {
                Text("Preview unavailable", tableName: "AgentPresentation", bundle: HanlinLocalization.bundle)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-a2ui-map-unavailable")
            }
        }
        .onAppear { mountID = UUID() }
        .onDisappear { mountID = nil }
        .onChange(of: isEnabled) {
            // Retained callbacks from a previously enabled mount cannot revive
            // after the original Surface becomes read-only or interactive again.
            if mountID != nil { mountID = UUID() }
        }
    }
}
#endif
