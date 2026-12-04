#if canImport(SwiftUI) && canImport(UIKit) && canImport(MapKit)
import Combine
import CoreLocation
import Foundation
import HanlinPresentationKit
import HanlinRichUI
import MapKit
import SwiftUI
import Testing
import UIKit

/// Actual public source-ID binding through the single shipping native Map.
/// Programmatic MKMapView selection is not physical touch or Host-action proof.
@Suite(.serialized)
@MainActor
struct HanlinMapPointSelectionTests {
    @Test
    func sourcePointBindingTracksOnlyCurrentUnambiguousNativeItems() async throws {
        // Preserve the original public entry point, including its exact labels.
        let _: (HanlinMapContent, Binding<MapSelection<MKMapItem>?>?,
                [String: MKMapItem], Bool, Bool, Color, Color) -> HanlinMapView =
            HanlinMapView.init(content:selection:resolvedMapItems:imageStyle:showsUserLocation:markerTint:routeTint:)
        let first = try point("first", 2, "First source", 31.7780, 35.2350)
        let second = try point("second", 7, "Second source", 31.7790, 35.2370)
        let line = [first.coordinate, second.coordinate]
        let model = HanlinMapPointFixture(content: try .init(points: [first, second]),
                                          selectedID: first.id)

        try await withHost(HanlinMapPointRoot(model: model)) { host in
            try await eventually("The real source-ID Map must mount and honor the caller's initial selection") {
                guard let map = findMap(in: host.view), map.window != nil else { return false }
                return isSelected(first.name, in: map) && annotation(second.name, in: map) != nil
            }
            let map = try #require(findMap(in: host.view))
            #expect(model.selectedID == first.id)
            #expect(model.writes.isEmpty,
                    "Rendering a valid initial selection must not rewrite the caller's value")
            map.setRegion(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: first.coordinate.latitude,
                                               longitude: first.coordinate.longitude),
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)), animated: false)
            let secondAnnotation = try #require(annotation(second.name, in: map))
            map.selectAnnotation(secondAnnotation, animated: false)
            try await eventually("Native selection must write the original second source ID") {
                model.selectedID == second.id && isSelected(second.name, in: map)
            }
            #expect(model.writes.last == second.id)
            let writesAfterSelection = model.writes.count

            model.content = try .init(points: [first, second], routes: [
                .init(id: "route", sourceIndex: 3, geometry: line)
            ])
            try await eventually("The actual route-only update must reach the native Map") {
                map.overlays.compactMap { $0 as? MKPolyline }.contains { $0.pointCount == 2 }
            }
            #expect(model.selectedID == second.id)
            #expect(model.writes.count == writesAfterSelection,
                    "A route-only update must retain the selected point without a synthetic event")
            #expect(findMap(in: host.view) === map)

            let changedSecond = try point(second.id, second.sourceIndex,
                "Changed second / מקור חדש", 31.7801, 35.2381)
            model.content = try .init(points: [first, changedSecond])
            try await eventually("Changed point content under the same ID must clear stale source selection") {
                annotation(changedSecond.name, in: map) != nil
                    && annotation(second.name, in: map) == nil
                    && model.selectedID == nil
            }
            #expect(model.writes.last == .some(nil))

            let sharedA = try point("shared-a", 11, "Shared source", 31.7787, 35.2354)
            let sharedB = HanlinMapPoint(id: "shared-b", sourceIndex: 18,
                name: sharedA.name, coordinate: sharedA.coordinate)
            let nativeShared = MKMapItem(location: CLLocation(
                latitude: sharedA.coordinate.latitude, longitude: sharedA.coordinate.longitude), address: nil)
            nativeShared.name = sharedA.name
            model.items = [sharedA.id: nativeShared, sharedB.id: nativeShared]
            model.content = try .init(points: [first, sharedA, sharedB])
            model.selectedID = first.id
            try await eventually("A unique source selection and the repeated native item must both be current") {
                isSelected(first.name, in: map) && annotation(sharedA.name, in: map) != nil
            }
            let ambiguous = try #require(annotation(sharedA.name, in: map))
            map.selectAnnotation(ambiguous, animated: false)
            try await eventually("A real selected native item with two source owners must not guess an ID") {
                model.selectedID == nil
            }
            #expect(model.writes.last == .some(nil))

            model.items = [sharedB.id: nativeShared]
            model.content = try .init(points: [first, sharedB], routes: [
                .init(id: "unique-route", sourceIndex: 21, geometry: line)
            ])
            try await eventually("The remaining single source owner must be installed before reselection") {
                annotation(sharedB.name, in: map) != nil
                    && map.overlays.compactMap { $0 as? MKPolyline }.contains { $0.pointCount == 2 }
            }
            let unique = try #require(annotation(sharedB.name, in: map))
            map.selectAnnotation(unique, animated: false)
            try await eventually("The actual now-unique occurrence must yield its own original source ID") {
                model.selectedID == sharedB.id
            }
            #expect(model.writes.last == sharedB.id)

            // Restoring a second owner makes the same native item ambiguous.
            // Reconciliation clears only local state; this API has no action hook.
            model.items = [sharedA.id: nativeShared, sharedB.id: nativeShared]
            model.content = try .init(points: [first, sharedA, sharedB])
            try await eventually("Restoring shared ownership must retire the point-specific selection") {
                model.selectedID == nil
                    && map.overlays.compactMap { $0 as? MKPolyline }.isEmpty
            }
            #expect(findMap(in: host.view) === map)
            #expect(!map.showsUserLocation)
        }
    }

    private func point(_ id: String, _ index: Int, _ name: String,
                       _ latitude: Double, _ longitude: Double) throws -> HanlinMapPoint {
        .init(id: id, sourceIndex: index, name: name,
              coordinate: try .init(latitude: latitude, longitude: longitude))
    }

    private func annotation(_ name: String, in map: MKMapView) -> (any MKAnnotation)? {
        map.annotations.first { !($0 is MKUserLocation) && ($0.title ?? nil) == name }
    }

    private func isSelected(_ name: String, in map: MKMapView) -> Bool {
        map.selectedAnnotations.contains { ($0.title ?? nil) == name }
    }

    private func findMap(in view: UIView) -> MKMapView? {
        if let map = view as? MKMapView { return map }
        return view.subviews.lazy.compactMap { findMap(in: $0) }.first
    }

    private func eventually(_ message: String, _ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(3))
        var observed = condition()
        while !observed, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            observed = condition()
        }
        try #require(observed, Comment(rawValue: message))
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive },
            "This source-ID Map case requires the original foreground UIKit test host")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(host)
    }
}

@MainActor
private final class HanlinMapPointFixture: ObservableObject {
    @Published var content: HanlinMapContent
    @Published var selectedID: String?
    @Published var items: [String: MKMapItem] = [:]
    var writes: [String?] = []

    init(content: HanlinMapContent, selectedID: String?) {
        self.content = content
        self.selectedID = selectedID
    }

    var binding: Binding<String?> {
        Binding(get: { self.selectedID }, set: {
            self.writes.append($0)
            self.selectedID = $0
        })
    }
}

@MainActor
private struct HanlinMapPointRoot: View {
    @ObservedObject var model: HanlinMapPointFixture

    var body: some View {
        HanlinMapView(content: model.content, selectedPointID: model.binding,
                      resolvedMapItems: model.items)
            .frame(width: 360, height: 300)
    }
}
#endif
