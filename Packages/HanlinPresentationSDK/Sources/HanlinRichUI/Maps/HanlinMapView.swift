import CoreLocation
import HanlinPresentationKit
import MapKit
import SwiftUI

/// The original native MapMessageBubble map body. Hosts retain selection,
/// provider lookup, source provenance and actions. This component performs no
/// search, directions request, identifier lookup or Host action.
///
/// Resolved items are keyed by display point ID, never by a possibly repeated
/// provider ID. The caller supplies only its own matching native results and
/// replaces an item instance when that result changes. Without a supplied binding,
/// selection is local to this view; choosing a pin never becomes a Host action.
///
/// The original MapSelection<MKMapItem> binding identifies a native item, not a
/// source occurrence. Several points may intentionally reference the same supplied
/// item. Display IDs keep those occurrences distinct, but do not turn native item
/// selection into an occurrence ID or authorize an action.
@MainActor
public struct HanlinMapView: View {
    private let content: HanlinMapContent
    private let resolvedMapItems: [String: MKMapItem]
    private let imageStyle: Bool
    private let showsUserLocation: Bool
    private let markerTint: Color
    private let routeTint: Color
    private let externalSelection: Binding<MapSelection<MKMapItem>?>?
    private var pointIDSelection: Binding<String?>? = nil
    @State private var localSelection: MapSelection<MKMapItem>?
    @State private var snapshot: Snapshot
    @State private var selectionMountID: UUID?

    public init(content: HanlinMapContent,
                selection: Binding<MapSelection<MKMapItem>?>? = nil,
                resolvedMapItems: [String: MKMapItem] = [:],
                imageStyle: Bool = false, showsUserLocation: Bool = false,
                markerTint: Color = .accentColor, routeTint: Color = .accentColor) {
        self.content = content
        self.resolvedMapItems = resolvedMapItems
        self.imageStyle = imageStyle
        self.showsUserLocation = showsUserLocation
        self.markerTint = markerTint
        self.routeTint = routeTint
        externalSelection = selection
        _snapshot = State(initialValue: Snapshot(content: content,
            resolvedMapItems: resolvedMapItems, previous: nil))
    }

    /// Local source-point selection for data-bound hosts. The original native
    /// item initializer remains unchanged. Neither this binding nor source
    /// reconciliation invokes an action; hosts use explicit, approved controls.
    ///
    /// A native item can select a source ID only when exactly one current
    /// occurrence owns it. Shared item identity never guesses an occurrence.
    public init(content: HanlinMapContent,
                selectedPointID: Binding<String?>,
                resolvedMapItems: [String: MKMapItem] = [:],
                imageStyle: Bool = false, showsUserLocation: Bool = false,
                markerTint: Color = .accentColor, routeTint: Color = .accentColor) {
        self.init(content: content, selection: nil,
                  resolvedMapItems: resolvedMapItems, imageStyle: imageStyle,
                  showsUserLocation: showsUserLocation,
                  markerTint: markerTint, routeTint: routeTint)
        pointIDSelection = selectedPointID
    }

    public var body: some View {
        mapWithFeatureAccessory
            .mapStyle(imageStyle ? .hybrid(elevation: .realistic) : .standard(elevation: .realistic))
            .mapControls {
                if showsUserLocation {
                    MapUserLocationButton()
                        .buttonBorderShape(.circle)
                }
                MapCompass()
                MapScaleView()
            }
            .onChange(of: inputs) {
                let replacement = Snapshot(content: content,
                    resolvedMapItems: resolvedMapItems, previous: snapshot)
                // Reconcile only a selection of our own old marker. A native map
                // feature remains MapKit's selection. No action is dispatched.
                if let pointIDSelection {
                    if let id = pointIDSelection.wrappedValue {
                        let old = snapshot.markers.first { $0.point.id == id }
                        let next = replacement.markers.first { $0.point.id == id }
                        if next == nil
                            || (old != nil && old?.point != next?.point)
                            || replacement.item(forPointID: id) == nil {
                            pointIDSelection.wrappedValue = nil
                        }
                    }
                    if let selected = localSelection?.value,
                       !replacement.markers.contains(where: { $0.item === selected }) {
                        localSelection = nil
                    }
                } else if let selected = selection.wrappedValue?.value,
                   !replacement.markers.contains(where: { $0.item === selected }) {
                    let previousOwners = snapshot.markers.filter { $0.item === selected }
                    if previousOwners.count == 1, let old = previousOwners.first {
                        selection.wrappedValue = replacement.markers.first(where: { $0.point == old.point })
                            .map { MapSelection($0.item) }
                    } else if !previousOwners.isEmpty {
                        // Several original occurrences shared this retired native
                        // item. Do not guess which one should become selected.
                        selection.wrappedValue = nil
                    }
                }
                snapshot = replacement
            }
            .onAppear { selectionMountID = UUID() }
            .onDisappear { selectionMountID = nil }
            .onChange(of: pointIDSelection != nil) {
                // A binding-mode change retires the old point-ID callbacks even
                // when the same native Map and source remain mounted.
                if selectionMountID != nil { selectionMountID = UUID() }
            }
    }

    @ViewBuilder
    private var mapWithFeatureAccessory: some View {
        #if os(iOS) || os(visionOS)
        map.mapFeatureSelectionAccessory(.callout)
        #else
        // The installed SDK declares this particular feature accessory unavailable
        // on macOS. Native point selection/accessories remain the same Map body.
        map
        #endif
    }

    private var selection: Binding<MapSelection<MKMapItem>?> {
        if let externalSelection { return externalSelection }
        guard let pointIDSelection else { return $localSelection }
        let capturedMountID = selectionMountID
        return Binding(
            get: {
                if let id = pointIDSelection.wrappedValue {
                    return snapshot.item(forPointID: id).map { MapSelection($0) }
                }
                // Keep a native feature's local callout without manufacturing a
                // source-point identity. Retired/ambiguous source items stay nil.
                return localSelection?.value == nil ? localSelection : nil
            },
            set: { value in
                // A retained binding cannot reinterpret an old source after the
                // original component has installed a different native snapshot.
                guard let capturedMountID, selectionMountID == capturedMountID,
                      snapshot.matches(content: content, resolvedMapItems: resolvedMapItems) else { return }
                // A current binding can still receive a delayed value for an old
                // native item. Reject it before changing either local or caller
                // state. Current shared items remain unrepresentable; genuine nil
                // and native features retain their normal local-selection path.
                if let item = value?.value,
                   !snapshot.markers.contains(where: { $0.item === item }) { return }
                localSelection = value
                let id = value?.value.flatMap { snapshot.uniquePointID(for: $0) }
                if pointIDSelection.wrappedValue != id {
                    pointIDSelection.wrappedValue = id
                }
            })
    }

    private var map: some View {
        Map(selection: selection) {
            ForEach(snapshot.content.routes) { route in
                if let geometry = route.geometry {
                    MapPolyline(coordinates: geometry.map {
                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                    })
                    .stroke(routeTint, lineWidth: 5)
                }
            }
            ForEach(snapshot.markers, id: \.point.id) { marker in
                Marker(item: marker.item)
                    .tint(markerTint)
                    .tag(MapSelection(marker.item))
            }
            .mapItemDetailSelectionAccessory(.callout)
            if showsUserLocation {
                UserAnnotation()
            }
        }
    }

    private struct Inputs: Equatable {
        let content: HanlinMapContent
        let resolvedItemIdentities: [String: ObjectIdentifier]
    }

    private var inputs: Inputs {
        .init(content: content, resolvedItemIdentities: Dictionary(
            uniqueKeysWithValues: content.points.compactMap { point in
                resolvedMapItems[point.id].map { (point.id, ObjectIdentifier($0)) }
            }))
    }

    private struct MarkerValue {
        let point: HanlinMapPoint
        let suppliedItem: MKMapItem?
        let item: MKMapItem
    }

    /// Component-local native marker identity, not a provider cache or result
    /// store. Unchanged full point values retain their MKMapItem across layouts.
    @MainActor
    private struct Snapshot {
        let content: HanlinMapContent
        let markers: [MarkerValue]

        func uniquePointID(for item: MKMapItem) -> String? {
            let owners = markers.filter { $0.item === item }
            return owners.count == 1 ? owners.first?.point.id : nil
        }

        func item(forPointID id: String) -> MKMapItem? {
            guard let marker = markers.first(where: { $0.point.id == id }),
                  uniquePointID(for: marker.item) == id else { return nil }
            return marker.item
        }

        func matches(content: HanlinMapContent, resolvedMapItems: [String: MKMapItem]) -> Bool {
            self.content == content && markers.allSatisfy {
                $0.suppliedItem === resolvedMapItems[$0.point.id]
            }
        }

        init(content: HanlinMapContent, resolvedMapItems: [String: MKMapItem],
             previous: Snapshot?) {
            self.content = content
            let old = Dictionary(uniqueKeysWithValues:
                (previous?.markers ?? []).map { ($0.point.id, $0) })
            markers = content.points.map { point in
                let supplied = resolvedMapItems[point.id]
                if let existing = old[point.id], existing.point == point,
                   existing.suppliedItem === supplied {
                    return existing
                }
                let item: MKMapItem
                if let supplied {
                    item = supplied
                } else {
                    item = MKMapItem(location: CLLocation(
                        latitude: point.coordinate.latitude,
                        longitude: point.coordinate.longitude), address: nil)
                    item.name = point.name
                }
                return .init(point: point, suppliedItem: supplied, item: item)
            }
        }
    }
}
