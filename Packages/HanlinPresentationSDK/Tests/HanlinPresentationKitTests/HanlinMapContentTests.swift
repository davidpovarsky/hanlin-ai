import Foundation
#if !HANLIN_MAP_CONTENT_PORTABLE_RUNNER
import Testing
@testable import HanlinPresentationKit
#endif

private enum MapContentChecks {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static func require(_ condition: @autoclosure () -> Bool,
                                _ message: String) throws {
        guard condition() else { throw Failure(description: message) }
    }

    private static func rejects(_ expected: HanlinMapContentError? = nil,
                                _ operation: () throws -> Void) throws {
        do {
            try operation()
        } catch {
            if let expected {
                try require(error as? HanlinMapContentError == expected,
                            "Reject with the actual display validation reason")
            }
            return
        }
        throw Failure(description: "Malformed display data must be rejected")
    }

    private static func coordinate(_ latitude: Double = 31.778,
                                   _ longitude: Double = 35.235) throws -> HanlinMapCoordinate {
        try .init(latitude: latitude, longitude: longitude)
    }

    private static func point(_ id: String, _ index: Int, provider: String? = nil,
                              name: String = "Actual place") throws -> HanlinMapPoint {
        .init(id: id, sourceIndex: index, providerIdentifier: provider,
              name: name, coordinate: try coordinate())
    }

    static func coordinatesPreserveRealZeroAndBoundaries() throws {
        for (latitude, longitude) in [(0.0, 0.0), (-90, -180), (90, 180), (31.778, 35.235)] {
            let value = try coordinate(latitude, longitude)
            try require(value.latitude == latitude && value.longitude == longitude,
                        "Do not clamp or manufacture a coordinate")
            let decoded = try JSONDecoder().decode(HanlinMapCoordinate.self,
                from: JSONEncoder().encode(value))
            try require(decoded == value, "Boundary coordinates must roundtrip exactly")
        }
        for latitude in [Double.nan, .infinity, -.infinity, -90.0001, 90.0001] {
            try rejects(.invalidCoordinate) { _ = try coordinate(latitude, 0) }
        }
        for longitude in [Double.nan, .infinity, -.infinity, -180.0001, 180.0001] {
            try rejects(.invalidCoordinate) { _ = try coordinate(0, longitude) }
        }
    }

    static func displayOccurrencesAreNotProviderIdentity() throws {
        let points = try [point("first", 4, provider: "same-provider", name: "מקום"),
                          point("second", 9, provider: "same-provider", name: "מקום"),
                          point("third", 12), point("fourth", 15)]
        let content = try HanlinMapContent(points: points)
        try require(content.points == points && content.points.count == 4,
                    "Repeated/missing provider IDs and equal names must retain every occurrence")
        try require(content.point(id: "second")?.sourceIndex == 9,
                    "Lookup uses the original display ID and original source position")
        try require(content.point(id: "same-provider") == nil,
                    "A provider ID is not a display occurrence ID")
        try require(content.points[2].providerIdentifier == nil,
                    "Do not fabricate an Apple identifier")
    }

    static func ambiguousDisplayIdentitiesAreRejected() throws {
        try rejects(.invalidPointIdentity) {
            _ = try HanlinMapContent(points: [point("same", 0), point("same", 1)])
        }
        try rejects(.invalidPointIdentity) {
            _ = try HanlinMapContent(points: [point("one", 2), point("two", 2)])
        }
        for (id, index) in [("", 0), (" \n", 0), ("negative", -1), ("overflow", Int.max)] {
            try rejects(.invalidPointIdentity) {
                _ = try HanlinMapContent(points: [point(id, index)])
            }
        }
        try rejects(.invalidRouteIdentity) {
            _ = try HanlinMapContent(points: [], routes: [
                .init(id: "same", sourceIndex: 0), .init(id: "same", sourceIndex: 1)])
        }
        try rejects(.invalidRouteIdentity) {
            _ = try HanlinMapContent(points: [], routes: [
                .init(id: "one", sourceIndex: 3), .init(id: "two", sourceIndex: 3)])
        }
        for (id, index) in [("", 0), (" \n", 0), ("negative", -1), ("overflow", Int.max)] {
            try rejects(.invalidRouteIdentity) {
                _ = try HanlinMapContent(points: [], routes: [.init(id: id, sourceIndex: index)])
            }
        }
    }

    static func geometryRemainsCompleteOrExplicitlyAbsent() throws {
        let geometry = try (0..<1_103).map { index in
            try coordinate(31 + Double(index) / 100_000, 35 + Double(index) / 100_000)
        }
        let routes: [HanlinMapRoute] = [
            .init(id: "first", sourceIndex: 6, distance: 100, geometry: geometry),
            .init(id: "second", sourceIndex: 8, distance: 100, geometry: Array(geometry.reversed())),
            .init(id: "missing", sourceIndex: 11, distance: 100, geometry: nil)
        ]
        let content = try HanlinMapContent(points: [point("origin", 1), point("destination", 7)],
                                           routes: routes)
        try require(content.routes == routes, "Equal distances must not collapse distinct routes")
        try require(content.routes[0].geometry == geometry
                    && content.routes[1].geometry == Array(geometry.reversed()),
                    "Do not truncate, simplify, reorder or infer supplied route geometry")
        try require(content.routes[2].geometry == nil,
                    "Do not join endpoints when the producer supplied no polyline")
        for invalid in [[], [try coordinate()]] {
            try rejects(.incompleteRouteGeometry) {
                _ = try HanlinMapContent(points: [],
                    routes: [.init(id: "route", sourceIndex: 0, geometry: invalid)])
            }
        }
    }

    static func measurementsRemainActualAndOptional() throws {
        let content = try HanlinMapContent(points: [], routes: [
            .init(id: "zero", sourceIndex: 1, distance: 0, expectedTravelTime: 0),
            .init(id: "missing", sourceIndex: 4),
            .init(id: "fractional", sourceIndex: 8, distance: 123.75, expectedTravelTime: 61.25)
        ])
        try require(content.routes[0].distance == 0 && content.routes[0].expectedTravelTime == 0,
                    "A real zero remains a real zero")
        try require(content.routes[1].distance == nil && content.routes[1].expectedTravelTime == nil,
                    "An absent measurement must not become zero")
        try require(content.routes[2].distance == 123.75
                    && content.routes[2].expectedTravelTime == 61.25,
                    "Display values retain actual producer precision")
        for invalid in [-0.1, Double.nan, .infinity, -.infinity] {
            try rejects(.invalidRouteMeasurement) {
                _ = try HanlinMapContent(points: [], routes: [
                    .init(id: "route", sourceIndex: 0, distance: invalid)])
            }
            try rejects(.invalidRouteMeasurement) {
                _ = try HanlinMapContent(points: [], routes: [
                    .init(id: "route", sourceIndex: 0, expectedTravelTime: invalid)])
            }
        }
    }

    static func decodingCannotBypassGeometryIdentityOrVersionValidation() throws {
        let valid = try HanlinMapContent(points: [point("point", 3)],
            routes: [.init(id: "route", sourceIndex: 4,
                           geometry: [coordinate(31, 35), coordinate(32, 36)])])
        let encoded = try JSONEncoder().encode(valid)
        guard let original = try JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              let originalPoints = original["points"] as? [[String: Any]],
              let originalRoutes = original["routes"] as? [[String: Any]] else {
            throw Failure(description: "Original encoded map source must contain its declared arrays")
        }
        func decode(_ value: [String: Any]) throws {
            _ = try JSONDecoder().decode(HanlinMapContent.self,
                from: JSONSerialization.data(withJSONObject: value))
        }

        var value = original
        value["version"] = 2
        try rejects(.unsupportedVersion(2)) { try decode(value) }
        value.removeValue(forKey: "version")
        try rejects { try decode(value) }

        for badCoordinate: Any in [["latitude": 91, "longitude": 0],
                                    ["latitude": 0], ["latitude": "31", "longitude": 35],
                                    ["latitude": true, "longitude": 35]] {
            var points = originalPoints
            points[0]["coordinate"] = badCoordinate
            value = original
            value["points"] = points
            try rejects { try decode(value) }
        }
        var points = originalPoints
        points.append(points[0])
        value = original
        value["points"] = points
        try rejects(.invalidPointIdentity) { try decode(value) }

        var routes = originalRoutes
        routes[0]["geometry"] = [["latitude": 31, "longitude": 35]]
        value = original
        value["routes"] = routes
        try rejects(.incompleteRouteGeometry) { try decode(value) }
        routes[0]["geometry"] = [["latitude": 31, "longitude": 35],
                                  ["latitude": 32, "longitude": 181]]
        value["routes"] = routes
        try rejects(.invalidCoordinate) { try decode(value) }
    }

    static func codedContentPreservesOriginalPositionsTextAndProviderFields() throws {
        let text = "שָׁלוֹם e\u{301} 👩🏽‍💻 <not-markup>"
        let content = try HanlinMapContent(points: [
            point("display/7", 7, provider: "opaque:original-provider", name: text),
            point("display/1", 1, provider: nil, name: "")
        ], routes: [
            .init(id: "route/5", sourceIndex: 5, name: text, distance: 12.5,
                  expectedTravelTime: 34.25,
                  geometry: [coordinate(31, 35), coordinate(32, 36)])
        ])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(content)
        let decoded = try JSONDecoder().decode(HanlinMapContent.self, from: bytes)
        try require(decoded == content && decoded.version == 1,
                    "The versioned map display value must roundtrip without provider reinterpretation")
        try require(decoded.points.map(\.sourceIndex) == [7, 1]
                    && decoded.points[0].name == text && decoded.points[1].name.isEmpty,
                    "Do not reorder source positions or fabricate a missing label")
        let encodedAgain = try encoder.encode(decoded)
        try require(encodedAgain == bytes, "Persist the same exact source values")
    }

    static func replacedOrLongSourcesAreNeverReidentifiedOrCapped() throws {
        let points = try (0..<1_101).map { try point("point/\($0)", $0) }
        let original = try HanlinMapContent(points: points)
        var replacement = points
        replacement[200] = .init(id: points[200].id, sourceIndex: 200,
            providerIdentifier: "new-provider", name: "Changed",
            coordinate: try coordinate(40, -74))
        replacement.remove(at: 201)
        let changed = try HanlinMapContent(points: replacement)
        try require(original.points == points && original.points.count == 1_101,
                    "Long source arrays remain complete and immutable")
        try require(changed.points.count == 1_100 && changed.point(id: "point/201") == nil,
                    "Removed data is not replaced by the next display row")
        try require(changed.point(id: "point/202")?.sourceIndex == 202,
                    "Do not renumber original source positions after removal")
        try require(changed.point(id: "point/200") != original.point(id: "point/200"),
                    "Full value changes remain visible even when an occurrence ID is retained")
        let empty = try HanlinMapContent(points: [])
        try require(empty.points.isEmpty && empty.routes.isEmpty,
                    "An empty map source must not invent a pin, route or user location")
    }
}

#if HANLIN_MAP_CONTENT_PORTABLE_RUNNER
@main private enum MapContentPortableRunner {
    static func main() throws {
        let cases: [(String, () throws -> Void)] = [
            ("actual coordinates", MapContentChecks.coordinatesPreserveRealZeroAndBoundaries),
            ("display/provider identity", MapContentChecks.displayOccurrencesAreNotProviderIdentity),
            ("ambiguous identity", MapContentChecks.ambiguousDisplayIdentitiesAreRejected),
            ("complete/absent geometry", MapContentChecks.geometryRemainsCompleteOrExplicitlyAbsent),
            ("actual measurements", MapContentChecks.measurementsRemainActualAndOptional),
            ("strict decoding", MapContentChecks.decodingCannotBypassGeometryIdentityOrVersionValidation),
            ("original source roundtrip", MapContentChecks.codedContentPreservesOriginalPositionsTextAndProviderFields),
            ("changed/long sources", MapContentChecks.replacedOrLongSourcesAreNeverReidentifiedOrCapped)
        ]
        for (name, run) in cases {
            try run()
            print("PASS: \(name)")
        }
        print("8 PASS / 0 FAIL")
    }
}
#else
@Suite struct HanlinMapContentTests {
    @Test func coordinatesPreserveRealZeroAndBoundaries() throws { try MapContentChecks.coordinatesPreserveRealZeroAndBoundaries() }
    @Test func displayOccurrencesAreNotProviderIdentity() throws { try MapContentChecks.displayOccurrencesAreNotProviderIdentity() }
    @Test func ambiguousDisplayIdentitiesAreRejected() throws { try MapContentChecks.ambiguousDisplayIdentitiesAreRejected() }
    @Test func geometryRemainsCompleteOrExplicitlyAbsent() throws { try MapContentChecks.geometryRemainsCompleteOrExplicitlyAbsent() }
    @Test func measurementsRemainActualAndOptional() throws { try MapContentChecks.measurementsRemainActualAndOptional() }
    @Test func decodingCannotBypassGeometryIdentityOrVersionValidation() throws { try MapContentChecks.decodingCannotBypassGeometryIdentityOrVersionValidation() }
    @Test func codedContentPreservesOriginalPositionsTextAndProviderFields() throws { try MapContentChecks.codedContentPreservesOriginalPositionsTextAndProviderFields() }
    @Test func replacedOrLongSourcesAreNeverReidentifiedOrCapped() throws { try MapContentChecks.replacedOrLongSourcesAreNeverReidentifiedOrCapped() }
}
#endif
