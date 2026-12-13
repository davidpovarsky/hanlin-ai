import Foundation
import Testing
import HanlinAgentActivityCore
import HanlinPresentationKit
import HanlinScriptDeviceServices
@testable import AI_Hanlin

/// Original App producer tests over Codable native DTO fixtures. They do not
/// call MapKit, invent native execution evidence, or open a Maps action.
@Suite("Original Apple Maps result presentation")
@MainActor
struct HanlinAppleMapsPresentationTests {
    private func coordinate(_ latitude: Double = 31.78,
                            _ longitude: Double = 35.22) -> [String: Double] {
        ["latitude": latitude, "longitude": longitude]
    }

    private func item(identifier: String? = nil, name: String? = "אותו מקום",
                      latitude: Double = 31.78, longitude: Double = 35.22) -> [String: Any] {
        var value: [String: Any] = [
            "coordinate": coordinate(latitude, longitude),
            "mapURL": "https://maps.apple.com/place?coordinate=\(latitude),\(longitude)"
        ]
        if let identifier { value["identifier"] = identifier }
        if let name { value["name"] = name }
        return value
    }

    private func route(name: String = "מסלול", distance: Double = 1200,
                       duration: Double = 300,
                       geometry: [[String: Double]]? = nil) -> [String: Any] {
        var value: [String: Any] = [
            "name": name, "distanceMeters": distance, "expectedTravelTimeSeconds": duration,
            "transport": "walking", "hasTolls": false, "hasHighways": false,
            "advisoryNotices": ["Original native notice"],
            "steps": [["instructions": "Continue", "distanceMeters": distance, "transport": "walking"]]
        ]
        if let geometry { value["geometry"] = geometry }
        return value
    }

    private func result(operation: String = "search", items: [[String: Any]] = [],
                        routes: [[String: Any]] = []) throws -> HanlinMapOperationResult {
        var object: [String: Any] = ["operation": operation, "items": items,
                                     "routes": routes, "categories": []]
        if operation == "categories" {
            object["categories"] = [["name": "Cafe", "rawValue": "MKPOICategoryCafe"]]
        }
        if operation == "map_url" {
            object["mapURL"] = "https://maps.apple.com/place?coordinate=31.78,35.22"
        }
        if operation == "eta" {
            object["eta"] = [
                "distanceMeters": 1200, "expectedTravelTimeSeconds": 300,
                "expectedDepartureDate": "2026-12-04T09:00:00.125Z",
                "expectedArrivalDate": "2026-12-04T09:05:00.125Z", "transport": "walking"
            ]
        }
        let bytes = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return try HanlinAppleJSONValueTransport.decodedDTOData(HanlinMapOperationResult.self, from: bytes)
    }

    private func originalCard() -> NativeUIBlock {
        let first = NativeUIAction(id: "native-open-first", type: .openURL,
            title: "פתח במפות", systemImage: "map",
            url: "https://maps.apple.com/place?coordinate=31.78,35.22")
        let second = NativeUIAction(id: "native-open-second", type: .openURL,
            title: "Open in Maps", systemImage: "map",
            url: "https://maps.apple.com/place?coordinate=31.79,35.23")
        let copy = NativeUIAction(id: "copy-original-response", type: .copyText,
            title: "Copy response", systemImage: "doc.on.doc", text: "Original response — שלום")
        return NativeUIBlock(id: "original-native-map-card", type: .card,
            title: "Original Apple Maps result", subtitle: "מקור", body: "Original body\nשלום",
            footnote: "Original provenance", systemImage: "map", imageURL: "https://example.invalid/native-preview.png",
            embeddedImageBase64: "AAAA", embeddedImageMIMEType: "image/png",
            url: "https://maps.apple.com/",
            items: [
                .init(id: "original-row-0", title: "אותו מקום", subtitle: "Original address 0",
                      body: "Original phone 0", actions: [first]),
                .init(id: "original-row-1", title: "אותו מקום", subtitle: "Original address 1",
                      body: "Original phone 1", actions: [second])
            ], keyValues: [.init(id: "original-distance", key: "distanceMeters", value: "1200")],
            actions: [copy],
            children: [.init(id: "original-route", type: .card, title: "Original route",
                             items: [.init(id: "original-step", title: "Original instruction")])],
            compactLineLimit: 2, compactItemLimit: 4, preferredExpandedPresentation: .fullScreen,
            allowsExpansion: true,
            file: .init(virtualPath: "Fixtures/map-result.json", area: .documents, scope: .app,
                        ownerID: "fixture", fileName: "map-result.json", mimeType: "application/json",
                        byteCount: 128, sha256: String(repeating: "a", count: 64)))
    }

    private func expectOnlyMapChanged(_ updated: NativeUIBlock, original: NativeUIBlock) {
        var restored = updated
        restored.mapPresentation = original.mapPresentation
        #expect(restored == original)
    }

    @Test func providerIdentityNeverCollapsesOriginalOccurrences() throws {
        let native = try result(items: [
            item(identifier: "same-provider", latitude: 31.78),
            item(identifier: "same-provider", latitude: 31.79),
            item(name: nil, latitude: 31.80),
            item(identifier: "apple-map-point-0", latitude: 31.81)
        ])
        let content = try #require(AppleNativeTool.mapPresentationContent(from: native))
        #expect(content.points.count == 4 && content.routes.isEmpty)
        #expect(content.points.map(\.sourceIndex) == [0, 1, 2, 3])
        #expect(Set(content.points.map(\.id)).count == 4)
        #expect(content.points.map(\.providerIdentifier) == native.items.map(\.identifier))
        #expect(content.points.map(\.name) == ["אותו מקום", "אותו מקום", "", "אותו מקום"])
        #expect(content.points.map(\.coordinate.latitude) == native.items.map(\.coordinate.latitude))
        let repeated = try #require(AppleNativeTool.mapPresentationContent(from: native))
        #expect(repeated == content)
    }

    @Test func completeNativeRouteGeometryAndEqualMeasurementsKeepTheirRows() throws {
        let geometry = (0..<1103).map { coordinate(31.0 + Double($0) / 10000, 35.0 + Double($0) / 20000) }
        let native = try result(operation: "directions", items: [item(), item(latitude: 31.9)], routes: [
            route(name: "זהה", geometry: geometry), route(name: "זהה")
        ])
        let content = try #require(AppleNativeTool.mapPresentationContent(from: native))
        #expect(content.routes.count == 2)
        #expect(content.routes.map(\.sourceIndex) == [0, 1])
        #expect(Set(content.routes.map(\.id)).count == 2)
        #expect(content.routes.map(\.distance) == native.routes.map { Optional($0.distanceMeters) })
        #expect(content.routes.map(\.expectedTravelTime) == native.routes.map { Optional($0.expectedTravelTimeSeconds) })
        let supplied = try #require(native.routes[0].geometry)
        let displayed = try #require(content.routes[0].geometry)
        #expect(displayed.count == 1103 && displayed.count == supplied.count)
        for (point, original) in zip(displayed, supplied) {
            #expect(point.latitude == original.latitude && point.longitude == original.longitude)
        }
        #expect(content.routes[1].geometry == nil)
    }

    @Test(arguments: ["directions", "eta"])
    func nativeEndpointsNeverBecomeInventedRouteGeometry(operation: String) throws {
        let native = try result(operation: operation,
            items: [item(latitude: 31.78), item(latitude: 31.9)],
            routes: operation == "directions" ? [route()] : [])
        let content = try #require(AppleNativeTool.mapPresentationContent(from: native))
        #expect(content.points.count == 2)
        #expect(content.routes.count == native.routes.count)
        #expect(content.routes.allSatisfy { $0.geometry == nil })
        #expect(content.points.map(\.coordinate.latitude) == native.items.map(\.coordinate.latitude))
    }

    @Test(arguments: ["pointLatitude", "pointLongitude", "routeLatitude", "negativeDistance",
                      "negativeDuration", "emptyGeometry", "shortGeometry"])
    func invalidDisplayPreservesOriginalResultAndCard(reason: String) throws {
        var places = [item(), item(latitude: 31.9)]
        var routes = [route(geometry: [coordinate(), coordinate(31.9, 35.3)])]
        switch reason {
        case "pointLatitude": places[1] = item(latitude: 91)
        case "pointLongitude": places[1] = item(longitude: 181)
        case "routeLatitude": routes = [route(geometry: [coordinate(), coordinate(91, 35)])]
        case "negativeDistance": routes = [route(distance: -1)]
        case "negativeDuration": routes = [route(duration: -1)]
        case "emptyGeometry": routes = [route(geometry: [])]
        default: routes = [route(geometry: [coordinate()])]
        }
        let native = try result(operation: "directions", items: places, routes: routes)
        let before = try HanlinAppleJSONValueTransport.encodedDTOData(native)
        let original = originalCard()
        let updated = AppleNativeTool.attachingMapPresentation(to: original, from: native)
        #expect(updated.mapPresentation == nil)
        #expect(updated == original)
        let after = try HanlinAppleJSONValueTransport.encodedDTOData(native)
        #expect(before == after)
    }

    @Test(arguments: ["search", "nearby", "categories", "map_url"])
    func emptyAndMetadataOnlyResultsClearOnlyStaleMapDisplay(operation: String) throws {
        let native = try result(operation: operation)
        let previousNative = try result(items: [item()])
        var original = originalCard()
        original.mapPresentation = try #require(AppleNativeTool.mapPresentationContent(from: previousNative))
        let updated = AppleNativeTool.attachingMapPresentation(to: original, from: native)
        #expect(updated.mapPresentation == nil)
        expectOnlyMapChanged(updated, original: original)
    }

    @Test func validDisplayPreservesTheOriginalCardAndActions() throws {
        let native = try result(items: [item(), item(latitude: 31.79, longitude: 35.23)])
        let before = try HanlinAppleJSONValueTransport.encodedDTOData(native)
        let original = originalCard()
        let updated = AppleNativeTool.attachingMapPresentation(to: original, from: native)
        #expect(updated.mapPresentation?.points.count == 2)
        expectOnlyMapChanged(updated, original: original)
        #expect(updated.items[0].actions[0].url != updated.items[1].actions[0].url)
        #expect(updated.actions == original.actions && updated.children == original.children)
        let after = try HanlinAppleJSONValueTransport.encodedDTOData(native)
        #expect(before == after)
    }
}
