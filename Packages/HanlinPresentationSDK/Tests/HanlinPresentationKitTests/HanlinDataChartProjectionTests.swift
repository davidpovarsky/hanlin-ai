import Foundation
#if !HANLIN_DATA_CHART_PORTABLE_RUNNER
import Testing
@testable import HanlinPresentationKit
#endif

/// The same assertions execute in the original package and the bounded portable
/// source gate. The latter is not a mounted Charts, UIKit or App acceptance.
private enum DataChartChecks {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static func require(_ condition: @autoclosure () -> Bool,
                                _ message: String) throws {
        guard condition() else { throw Failure(description: message) }
    }

    private static func point(_ index: Int, value: Double?, series: String = "a",
                              label: String? = nil, x: Double? = nil,
                              id: String? = nil) -> HanlinDataChartPoint {
        .init(id: id ?? "point-\(index)", sourceIndex: index, seriesID: series,
              seriesLabel: "Shared visible label", label: label ?? "Row \(index)",
              value: value, x: x)
    }

    static func signedZeroAndMissingValuesRemainTruthful() throws {
        let input = [point(0, value: -2.5), point(1, value: 0),
                     point(2, value: nil), point(3, value: .infinity),
                     point(4, value: -.infinity), point(5, value: .nan),
                     point(6, value: 12)]
        for kind in [HanlinDataChartKind.bar, .line, .area, .horizontalBar] {
            let result = HanlinDataChartProjection(kind: kind, points: input)
            try require(result.points.map(\.sourceIndex) == [0, 1, 6], "Do not turn missing or nonfinite values into zero")
            try require(result.points.map(\.value) == [-2.5, 0, 12], "Preserve supplied signed values and zero")
            try require(result.rejectedPointCount == 4, "Make unavailable values explicit")
            try require(result.point(id: "point-2") == nil, "An unavailable point cannot be selected")
            try require(result.sourcePoints.count == input.count, "Retain the unfiltered source positions")
        }
    }

    static func filteringKeepsStableSourceIdentityAndDuplicateLabels() throws {
        let input = [point(0, value: 5, series: "first", label: "שלום"),
                     point(1, value: 6, series: "second", label: "שלום"),
                     point(2, value: 7, series: "first", label: "e\u{301} 👩🏽‍💻")]
        let all = HanlinDataChartProjection(kind: .line, points: input)
        let filtered = HanlinDataChartProjection(kind: .line, points: input,
                                                 hiddenGroupIDs: ["first", "unknown"])
        try require(all.groups.map(\.id) == ["first", "second"], "Equal labels must not combine separate source series")
        try require(filtered.groups == all.groups, "Hidden groups remain available to show again")
        try require(filtered.points == [input[1]], "Filter by stable identity, not translated label")
        try require(filtered.points[0].sourceIndex == 1, "Do not renumber filtered source")
        try require(filtered.point(id: input[0].id) == nil, "Hidden selection is unavailable without mutating its binding")
        try require(filtered.sourcePoints == input && all.points == input, "Projection must not mutate source data")
        try require(all.selectionCandidates(category: "שלום").map(\.id) == [input[0].id, input[1].id],
                    "Stacked categorical hits must preserve every real series candidate")
        try require(filtered.selectionCandidates(category: "שלום") == [input[1]]
                    && all.selectionCandidates(category: "missing").isEmpty,
                    "Selection candidates must follow the visible source without guessing a series")
    }

    static func ambiguousIdentitiesFailClosed() throws {
        let duplicateID = [point(0, value: 1, id: "same"), point(1, value: 2, id: "same")]
        let duplicateIndex = [point(3, value: 1, id: "one"), point(3, value: 2, id: "two")]
        let conflictingLabels: [HanlinDataChartPoint] = [
            .init(id: "one", sourceIndex: 0, seriesID: "a", seriesLabel: "First", label: "A", value: 1),
            .init(id: "two", sourceIndex: 1, seriesID: "a", seriesLabel: "Other", label: "B", value: 2)
        ]
        for input in [duplicateID, duplicateIndex, conflictingLabels] {
            let result = HanlinDataChartProjection(kind: .bar, points: input)
            try require(result.points.isEmpty && result.rejectedPointCount == 2,
                        "Ambiguous source identity cannot route selection")
        }
        for index in [-1, Int.max] {
            let result = HanlinDataChartProjection(kind: .bar, points: [point(index, value: 3)])
            try require(result.points.isEmpty && result.rejectedPointCount == 1, "Invalid source indices must stay unavailable")
        }
    }

    static func nativePieSelectionUsesRealPositiveIntervals() throws {
        let input = [point(0, value: 0), point(1, value: 2),
                     point(2, value: -4), point(3, value: nil), point(4, value: 3)]
        let pie = HanlinDataChartProjection(kind: .pie, points: input)
        try require(pie.points.map(\.sourceIndex) == [0, 1, 4], "Zero remains real data; negative/missing sectors do not become positive")
        try require(pie.pieTotal == 5 && pie.rejectedPointCount == 2, "Use the actual admitted sum")
        try require(pie.point(atPieValue: 0)?.id == input[1].id, "A zero sector owns no selection interval")
        try require(pie.point(atPieValue: 1.999)?.id == input[1].id, "Select first real interval")
        try require(pie.point(atPieValue: 2)?.id == input[4].id, "Shared boundary belongs to following sector")
        try require(pie.point(atPieValue: 4.999)?.id == input[4].id, "Select final real interval")
        for invalid in [Double.nan, .infinity, -1, 5] {
            try require(pie.point(atPieValue: invalid) == nil, "Out-of-domain selection must be unavailable")
        }
        try require(pie.pieSelectionValue(forID: input[0].id) == nil, "Zero has no representative angle value")
        try require(pie.pieSelectionValue(forID: input[4].id) == 3.5, "Caller selection maps back to its real interval")
        let filtered = HanlinDataChartProjection(kind: .pie, points: input, hiddenGroupIDs: [input[1].id])
        try require(filtered.pieTotal == 3 && filtered.point(atPieValue: 0)?.id == input[4].id,
                    "Pie filtering uses slice identity and recomputes selection intervals")
    }

    static func overflowingPieTotalIsExplicitWithoutRescalingData() throws {
        let input = [point(0, value: .greatestFiniteMagnitude), point(1, value: .greatestFiniteMagnitude)]
        let result = HanlinDataChartProjection(kind: .pie, points: input)
        try require(result.points.isEmpty && result.rejectedPointCount == 2 && result.pieTotal == 0,
                    "Do not submit an infinite total to native Charts")
        try require(result.sourcePoints == input && result.groups.count == 2, "Keep source and filtering available")
        let one = HanlinDataChartProjection(kind: .pie, points: input, hiddenGroupIDs: [input[1].id])
        try require(one.points == [input[0]] && one.pieTotal == .greatestFiniteMagnitude,
                    "Filtering may make the unchanged finite source representable")
    }

    static func scatterRequiresBothRealFiniteCoordinates() throws {
        let input = [point(0, value: -5, x: 2), point(1, value: 0, x: 0),
                     point(2, value: 3), point(3, value: 3, x: .nan),
                     point(4, value: .infinity, x: 1)]
        let result = HanlinDataChartProjection(kind: .scatter, points: input)
        try require(result.points == Array(input.prefix(2)) && result.rejectedPointCount == 3,
                    "Neither missing axis is synthesized")
        try require(result.points[0].x == 2 && result.points[0].value == -5, "Preserve signed Cartesian coordinates")
    }

    static func originalOpenUIAdapterPreservesNestedSourceAndHidesObjectLabels() throws {
        func series(_ values: [PresentationValue]) -> PresentationValue {
            .object(["props": .object(["category": .string("Actual"), "values": .array(values)])])
        }
        let properties: [String: PresentationValue] = [
            "labels": .array([.string("שָׁלוֹם"), .object(["hidden": .string("private payload")]), .string("Third")]),
            "series": .array([series([.number(10), .null, .number(-3)]),
                              series([.number(0), .number(2)])])
        ]
        guard let result = HanlinDataChartProjection(openUITypeName: "BarChart", properties: properties)
        else { throw Failure(description: "Original BarChart mapping must exist") }
        try require(result.points.map(\.id) == ["0/0", "0/2", "1/0", "1/1"], "Use the original nested source indices")
        try require(result.points.map(\.sourceIndex) == [0, 2, 3, 4], "Keep original flattened source positions across missing data")
        try require(result.points.map(\.value) == [10, -3, 0, 2] && result.rejectedPointCount == 1,
                    "No numeric or JSON coercion")
        try require(result.points.last?.label == "2", "An ordinal may label an unlabeled slot; object JSON must stay hidden")
        try require(!result.sourcePoints.contains { $0.label.contains("private payload") }, "Do not reveal nested payload in labels")
        try require(result.groups.map(\.id) == ["0", "1"], "Repeated category labels remain separate series identities")
    }

    static func originalPieScatterAndUnsupportedTypesStayDistinct() throws {
        let pie = HanlinDataChartProjection(openUITypeName: "PieChart", properties: [
            "values": .array([.number(0), .number(3), .string("4")])
        ])
        try require(pie?.points.map(\.id) == ["pie/0", "pie/1"] && pie?.rejectedPointCount == 1,
                    "Do not parse string data as numeric sectors")
        let scatter = HanlinDataChartProjection(openUITypeName: "ScatterChart", properties: [
            "datasets": .array([.object(["props": .object([
                "name": .string("Measured"),
                "points": .array([
                    .object(["props": .object(["x": .number(-2), "y": .number(7)])]),
                    .object(["props": .object(["x": .number(1), "y": .null])])
                ])
            ])])])
        ])
        try require(scatter?.points.count == 1 && scatter?.points.first?.x == -2
                    && scatter?.points.first?.value == 7 && scatter?.rejectedPointCount == 1,
                    "Consume the original ScatterSeries/ScatterPoint props only")
        for unsupported in ["RadarChart", "RadialChart", "Map", "Unknown"] {
            try require(HanlinDataChartProjection(openUITypeName: unsupported, properties: [:]) == nil,
                        "Do not replace the existing polar or unrelated renderer")
        }
    }

    static func longAndChangedSourcesAreNeverSilentlyCappedOrReidentified() throws {
        let source = (0..<1101).map { point($0, value: Double($0), series: $0.isMultiple(of: 2) ? "even" : "odd") }
        let all = HanlinDataChartProjection(kind: .bar, points: source)
        try require(all.points == source && all.points.last?.sourceIndex == 1100, "All source points remain available")
        let changed = HanlinDataChartProjection(kind: .bar, points: source.filter { $0.sourceIndex != 200 })
        try require(changed.point(id: "point-200") == nil && changed.point(id: "point-201")?.sourceIndex == 201,
                    "Removed selection must not select the replacement at the same visual row")
        try require(changed.points.count == 1100 && changed.rejectedPointCount == 0, "Data changes do not fabricate or cap rows")
    }
}

#if HANLIN_DATA_CHART_PORTABLE_RUNNER
@main private enum DataChartPortableRunner {
    static func main() throws {
        let cases: [(String, () throws -> Void)] = [
            ("signed/missing", DataChartChecks.signedZeroAndMissingValuesRemainTruthful),
            ("filter/source identity", DataChartChecks.filteringKeepsStableSourceIdentityAndDuplicateLabels),
            ("ambiguous identity", DataChartChecks.ambiguousIdentitiesFailClosed),
            ("pie native selection", DataChartChecks.nativePieSelectionUsesRealPositiveIntervals),
            ("pie overflow", DataChartChecks.overflowingPieTotalIsExplicitWithoutRescalingData),
            ("scatter coordinates", DataChartChecks.scatterRequiresBothRealFiniteCoordinates),
            ("original OpenUI mapping", DataChartChecks.originalOpenUIAdapterPreservesNestedSourceAndHidesObjectLabels),
            ("original type boundaries", DataChartChecks.originalPieScatterAndUnsupportedTypesStayDistinct),
            ("long/changed sources", DataChartChecks.longAndChangedSourcesAreNeverSilentlyCappedOrReidentified)
        ]
        for (name, run) in cases { try run(); print("PASS: \(name)") }
        print("9 PASS / 0 FAIL")
    }
}
#else
@Suite struct HanlinDataChartProjectionTests {
    @Test func signedZeroAndMissingValuesRemainTruthful() throws { try DataChartChecks.signedZeroAndMissingValuesRemainTruthful() }
    @Test func filteringKeepsStableSourceIdentityAndDuplicateLabels() throws { try DataChartChecks.filteringKeepsStableSourceIdentityAndDuplicateLabels() }
    @Test func ambiguousIdentitiesFailClosed() throws { try DataChartChecks.ambiguousIdentitiesFailClosed() }
    @Test func nativePieSelectionUsesRealPositiveIntervals() throws { try DataChartChecks.nativePieSelectionUsesRealPositiveIntervals() }
    @Test func overflowingPieTotalIsExplicitWithoutRescalingData() throws { try DataChartChecks.overflowingPieTotalIsExplicitWithoutRescalingData() }
    @Test func scatterRequiresBothRealFiniteCoordinates() throws { try DataChartChecks.scatterRequiresBothRealFiniteCoordinates() }
    @Test func originalOpenUIAdapterPreservesNestedSourceAndHidesObjectLabels() throws { try DataChartChecks.originalOpenUIAdapterPreservesNestedSourceAndHidesObjectLabels() }
    @Test func originalPieScatterAndUnsupportedTypesStayDistinct() throws { try DataChartChecks.originalPieScatterAndUnsupportedTypesStayDistinct() }
    @Test func longAndChangedSourcesAreNeverSilentlyCappedOrReidentified() throws { try DataChartChecks.longAndChangedSourcesAreNeverSilentlyCappedOrReidentified() }
}
#endif
