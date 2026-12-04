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

/// The shipping shared Map is mounted in a foreground UIKit host. Selection is
/// driven through MKMapView's public native API; this is not physical touch,
/// VoiceOver, provider/service, permission, App, or network-result acceptance.
@Suite(.serialized)
@MainActor
struct HanlinMapViewLifecycleTests {
    @Test
    func nativeMapPreservesGeometryAndRejectsRetiredSelection() async throws {
        let first = try point(id: "first", index: 2, name: "Source one / מקור",
                              latitude: 31.7780, longitude: 35.2350)
        let second = try point(id: "second", index: 7, name: "Source two",
                               latitude: 31.7790, longitude: 35.2370)
        let pathA = try coordinates([(31.7780, 35.2350), (31.7784, 35.2356), (31.7790, 35.2370)])
        let pathB = try coordinates([(31.7780, 35.2350), (31.7781, 35.2348),
                                    (31.7793, 35.2364), (31.7790, 35.2370)])
        let changedPath = try coordinates([(31.7780, 35.2350), (31.7779, 35.2361),
                                          (31.7786, 35.2372), (31.7790, 35.2370)])
        let original = try HanlinMapContent(points: [first, second], routes: [
            .init(id: "route-one", sourceIndex: 4, distance: 500, geometry: pathA),
            .init(id: "route-two", sourceIndex: 9, distance: 500, geometry: pathB),
            .init(id: "without-geometry", sourceIndex: 12, distance: 0)
        ])
        let model = HanlinMountedMapFixture(content: original)

        try await withHost(HanlinMountedMapRoot(model: model)) { host in
            try await eventually("The real MapKit view must mount in the foreground host") {
                findMap(in: host.view)?.window != nil
            }
            let map = try #require(findMap(in: host.view))
            try await eventually("Both real source pins and both complete polylines must be installed") {
                annotation(in: map, named: first.name) != nil
                    && annotation(in: map, named: second.name) != nil
                    && hasGeometry([pathA, pathB], in: map)
            }
            #expect(!map.showsUserLocation)
            #expect(map.overlays.compactMap { $0 as? MKPolyline }.count == 2,
                    "The route without geometry must not invent an endpoint line")
            let originalWidth = map.bounds.width
            try #require(originalWidth > 250)
            map.setRegion(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: first.coordinate.latitude,
                                               longitude: first.coordinate.longitude),
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)), animated: false)
            let firstAnnotation = try #require(annotation(in: map, named: first.name))
            map.selectAnnotation(firstAnnotation, animated: false)
            try await eventually("A real native pin selection must reach the original binding") {
                model.selection?.value != nil
            }
            let selectedOriginal = try #require(model.selection?.value)
            #expect(selectedOriginal.name == first.name)

            // A route/layout-only update must retain the exact selected native
            // item. Actual changed overlays and width prove the update was seen.
            model.content = try HanlinMapContent(points: [first, second], routes: [
                .init(id: "route-one", sourceIndex: 4, distance: 500, geometry: changedPath),
                .init(id: "route-two", sourceIndex: 9, distance: 500, geometry: pathB)
            ])
            model.width = 280
            host.view.setNeedsLayout()
            try await eventually("Current geometry and narrow layout must update the same native Map") {
                hasGeometry([changedPath, pathB], in: map)
                    && map.bounds.width < originalWidth - 20
            }
            #expect(findMap(in: host.view) === map)
            #expect(model.selection?.value === selectedOriginal)

            // The original full point still exists. A newly supplied native
            // result may replace its local item without losing that selection.
            let resolvedFirst = nativeItem(for: first, name: "Resolved source one")
            model.items = [first.id: resolvedFirst]
            try await eventually("A unique unchanged point must select its new supplied native item") {
                annotation(in: map, named: "Resolved source one") != nil
                    && model.selection?.value === resolvedFirst
            }
            #expect(findMap(in: host.view) === map)

            // Reusing a display ID does not make changed source data the same
            // selected point. Observe its actual new pin before checking nil.
            let changedFirst = try point(id: first.id, index: first.sourceIndex,
                name: "Changed source / מקור חדש", latitude: 31.7801, longitude: 35.2381)
            model.items = [:]
            model.content = try HanlinMapContent(points: [changedFirst, second])
            try await eventually("Changed source under the same display ID must retire old selection") {
                annotation(in: map, named: changedFirst.name) != nil
                    && annotation(in: map, named: "Resolved source one") == nil
                    && map.overlays.compactMap { $0 as? MKPolyline }.isEmpty
                    && model.selection == nil
            }

            // Two source occurrences deliberately share one actual native item.
            // The external binding remains item-level, not occurrence authority.
            let duplicateA = try point(id: "occurrence-a", index: 11,
                name: "Shared native source", latitude: 31.7787, longitude: 35.2354)
            let duplicateB = HanlinMapPoint(id: "occurrence-b", sourceIndex: 18,
                providerIdentifier: duplicateA.providerIdentifier, name: duplicateA.name,
                coordinate: duplicateA.coordinate)
            let shared = nativeItem(for: duplicateA, name: duplicateA.name)
            model.items = [duplicateA.id: shared, duplicateB.id: shared]
            model.content = try HanlinMapContent(points: [duplicateA, duplicateB], routes: [
                .init(id: "shared-route", sourceIndex: 21, geometry: pathA)
            ])
            try await eventually("The repeated native source and its actual current geometry must mount") {
                annotation(in: map, named: duplicateA.name) != nil
                    && hasGeometry([pathA], in: map)
            }
            let sharedAnnotation = try #require(annotation(in: map, named: duplicateA.name))
            map.selectAnnotation(sharedAnnotation, animated: false)
            try await eventually("Selecting the shared real pin must retain its native item identity") {
                model.selection?.value === shared
            }

            model.items = [duplicateB.id: shared]
            model.content = try HanlinMapContent(points: [duplicateB], routes: [
                .init(id: "shared-route", sourceIndex: 21, geometry: pathB)
            ])
            try await eventually("Removing one source occurrence must process current route data") {
                hasGeometry([pathB], in: map)
            }
            #expect(model.selection?.value === shared,
                    "A still-present native item must not lose selection with a removed sibling")

            // Restore both owners, then retire their common item. No first
            // occurrence may be guessed as the replacement selected item.
            model.items = [duplicateA.id: shared, duplicateB.id: shared]
            model.content = try HanlinMapContent(points: [duplicateA, duplicateB], routes: [
                .init(id: "shared-route", sourceIndex: 21, geometry: changedPath)
            ])
            try await eventually("Both original owners must be current before retiring their shared item") {
                hasGeometry([changedPath], in: map)
            }
            #expect(model.selection?.value === shared)
            let replacementA = nativeItem(for: duplicateA, name: duplicateA.name)
            let replacementB = nativeItem(for: duplicateB, name: duplicateB.name)
            model.items = [duplicateA.id: replacementA, duplicateB.id: replacementB]
            model.content = try HanlinMapContent(points: [duplicateA, duplicateB], routes: [
                .init(id: "shared-route", sourceIndex: 21, geometry: pathA)
            ])
            try await eventually("An ambiguously retired item must clear rather than choose an occurrence") {
                hasGeometry([pathA], in: map) && model.selection == nil
            }
            #expect(findMap(in: host.view) === map)
            #expect(model.content.points.map(\.sourceIndex) == [11, 18])
            #expect(!map.showsUserLocation)
        }
    }

    private func point(id: String, index: Int, name: String,
                       latitude: Double, longitude: Double) throws -> HanlinMapPoint {
        .init(id: id, sourceIndex: index, providerIdentifier: nil, name: name,
              coordinate: try .init(latitude: latitude, longitude: longitude))
    }

    private func coordinates(_ values: [(Double, Double)]) throws -> [HanlinMapCoordinate] {
        try values.map { try .init(latitude: $0.0, longitude: $0.1) }
    }

    private func nativeItem(for point: HanlinMapPoint, name: String) -> MKMapItem {
        let item = MKMapItem(location: CLLocation(latitude: point.coordinate.latitude,
                                                  longitude: point.coordinate.longitude), address: nil)
        item.name = name
        return item
    }

    private func annotation(in map: MKMapView, named name: String) -> (any MKAnnotation)? {
        map.annotations.first { !($0 is MKUserLocation) && ($0.title ?? nil) == name }
    }

    private func hasGeometry(_ expected: [[HanlinMapCoordinate]], in map: MKMapView) -> Bool {
        let actual = map.overlays.compactMap { $0 as? MKPolyline }
        guard actual.count == expected.count else { return false }
        // MapKit is free to reorder overlay storage; every original vertex and
        // order within each distinct polyline must nevertheless be preserved.
        var remaining = actual
        for path in expected {
            guard let index = remaining.firstIndex(where: { polyline in
                guard polyline.pointCount == path.count else { return false }
                return path.indices.allSatisfy { vertex in
                    let coordinate = polyline.points()[vertex].coordinate
                    return abs(coordinate.latitude - path[vertex].latitude) < 0.0000001
                        && abs(coordinate.longitude - path[vertex].longitude) < 0.0000001
                }
            }) else { return false }
            remaining.remove(at: index)
        }
        return remaining.isEmpty
    }

    private func findMap(in view: UIView) -> MKMapView? {
        if let map = view as? MKMapView { return map }
        return view.subviews.lazy.compactMap { findMap(in: $0) }.first
    }

    private func eventually(_ message: String, _ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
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
            "This native Map case requires an actual foreground test-host scene")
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
private final class HanlinMountedMapFixture: ObservableObject {
    @Published var content: HanlinMapContent
    @Published var selection: MapSelection<MKMapItem>?
    @Published var items: [String: MKMapItem] = [:]
    @Published var width: CGFloat = 360

    init(content: HanlinMapContent) {
        self.content = content
    }
}

@MainActor
private struct HanlinMountedMapRoot: View {
    @ObservedObject var model: HanlinMountedMapFixture

    var body: some View {
        HanlinMapView(content: model.content, selection: $model.selection,
            resolvedMapItems: model.items)
            .frame(width: model.width, height: 300)
    }
}
#endif
