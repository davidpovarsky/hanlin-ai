import Foundation

/// The existing non-polar Apple Charts mappings. Radar and radial charts retain
/// their original implementation and are deliberately not aliases of these.
public enum HanlinDataChartKind: String, CaseIterable, Sendable {
    case bar, line, area, horizontalBar, pie, scatter

    public init?(openUITypeName: String) {
        switch openUITypeName {
        case "BarChart": self = .bar
        case "LineChart": self = .line
        case "AreaChart": self = .area
        case "HorizontalBarChart": self = .horizontalBar
        case "PieChart": self = .pie
        case "ScatterChart": self = .scatter
        default: return nil
        }
    }
}

/// Identity belongs to the caller's original, unfiltered source. sourceIndex is
/// the position in that source point sequence, not a filtered/table row offset.
/// Missing or nonnumeric values stay nil; the projection never invents zero.
public struct HanlinDataChartPoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let sourceIndex: Int
    public let seriesID: String
    public let seriesLabel: String
    public let label: String
    public let value: Double?
    public let x: Double?

    public init(id: String, sourceIndex: Int, seriesID: String, seriesLabel: String,
                label: String, value: Double?, x: Double? = nil) {
        self.id = id
        self.sourceIndex = sourceIndex
        self.seriesID = seriesID
        self.seriesLabel = seriesLabel
        self.label = label
        self.value = value
        self.x = x
    }
}

public struct HanlinDataChartGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let sourceIndex: Int

    public init(id: String, label: String, sourceIndex: Int) {
        self.id = id
        self.label = label
        self.sourceIndex = sourceIndex
    }
}

/// A pure projection of supplied data. Filtering, lookup and selection do not
/// mutate the source, perform actions, coerce JSON objects into labels or cap
/// the number of data points. Ambiguous identities are unavailable.
public struct HanlinDataChartProjection: Equatable, Sendable {
    public let kind: HanlinDataChartKind
    public let sourcePoints: [HanlinDataChartPoint]
    public let points: [HanlinDataChartPoint]
    public let groups: [HanlinDataChartGroup]
    public let rejectedPointCount: Int
    public let pieTotal: Double

    public init(kind: HanlinDataChartKind, points sourcePoints: [HanlinDataChartPoint],
                hiddenGroupIDs: Set<String> = []) {
        self.kind = kind
        self.sourcePoints = sourcePoints
        var idCounts: [String: Int] = [:]
        var indexCounts: [Int: Int] = [:]
        var seriesLabels: [String: Set<String>] = [:]
        for point in sourcePoints {
            idCounts[point.id, default: 0] += 1
            indexCounts[point.sourceIndex, default: 0] += 1
            seriesLabels[point.seriesID, default: []].insert(point.seriesLabel)
        }

        var admitted: [HanlinDataChartPoint] = []
        var rejected = 0
        for point in sourcePoints {
            guard !point.id.isEmpty, !point.seriesID.isEmpty,
                  point.sourceIndex >= 0, point.sourceIndex < Int.max,
                  idCounts[point.id] == 1, indexCounts[point.sourceIndex] == 1,
                  seriesLabels[point.seriesID]?.count == 1,
                  let value = point.value, value.isFinite,
                  kind != .pie || value >= 0,
                  kind != .scatter || point.x?.isFinite == true else {
                rejected += 1
                continue
            }
            admitted.append(point)
        }

        var groupIDs: Set<String> = []
        var groups: [HanlinDataChartGroup] = []
        for point in admitted {
            let groupID = kind == .pie ? point.id : point.seriesID
            if groupIDs.insert(groupID).inserted {
                groups.append(.init(id: groupID,
                    label: kind == .pie ? point.label : point.seriesLabel,
                    sourceIndex: point.sourceIndex))
            }
        }
        self.groups = groups
        var visible = admitted.filter {
            !hiddenGroupIDs.contains(kind == .pie ? $0.id : $0.seriesID)
        }
        let total = kind == .pie ? visible.reduce(0) { $0 + ($1.value ?? 0) } : 0
        // Each finite value can be valid while their pie total is unrepresentable.
        // Do not feed infinity into Charts or rescale the supplied numbers.
        if !total.isFinite {
            rejected += visible.count
            visible = []
        }
        self.points = visible
        self.pieTotal = total.isFinite ? total : 0
        self.rejectedPointCount = rejected
    }

    public func point(id: String?) -> HanlinDataChartPoint? {
        guard let id else { return nil }
        return points.first { $0.id == id }
    }

    /// A categorical native hit can identify several real points in a stacked
    /// chart. Return the original candidates for explicit selection; never guess
    /// a series from an unstacked endpoint or synthesize an aggregate point.
    public func selectionCandidates(category: String) -> [HanlinDataChartPoint] {
        points.filter { $0.label == category }
    }

    /// Matches the native sector selection's cumulative value. Zero sectors
    /// occupy no interval; an upper boundary belongs to the following sector.
    public func point(atPieValue value: Double?) -> HanlinDataChartPoint? {
        guard kind == .pie, let value, value.isFinite,
              value >= 0, value < pieTotal else { return nil }
        var upper = 0.0
        for point in points {
            upper += point.value ?? 0
            if value < upper { return point }
        }
        return nil
    }

    /// A representative cumulative value for an existing positive sector.
    /// This keeps native selection synchronized with a caller-owned selection.
    public func pieSelectionValue(forID id: String?) -> Double? {
        guard kind == .pie, let id else { return nil }
        var lower = 0.0
        for point in points {
            let value = point.value ?? 0
            if point.id == id { return value > 0 ? lower + value / 2 : nil }
            lower += value
        }
        return nil
    }

    /// Reuses the original evaluator's already-resolved properties. This does
    /// not evaluate expressions, create bindings or advertise another catalog.
    public init?(openUITypeName: String, properties: [String: PresentationValue],
                 hiddenGroupIDs: Set<String> = []) {
        guard let kind = HanlinDataChartKind(openUITypeName: openUITypeName) else { return nil }
        let labels = properties["labels"]?.array ?? []
        var points: [HanlinDataChartPoint] = []
        switch kind {
        case .pie:
            for (index, value) in (properties["values"]?.array ?? []).enumerated() {
                let label = Self.sourceLabel(labels.indices.contains(index) ? labels[index] : nil,
                                             ordinal: index + 1)
                points.append(.init(id: "pie/\(index)", sourceIndex: index,
                    seriesID: "pie", seriesLabel: "", label: label, value: value.number))
            }
        case .scatter:
            for (seriesIndex, item) in (properties["datasets"]?.array ?? []).enumerated() {
                let props = item.object?["props"]?.object ?? [:]
                for (index, item) in (props["points"]?.array ?? []).enumerated() {
                    let point = item.object?["props"]?.object ?? [:]
                    points.append(.init(id: "\(seriesIndex)/\(index)", sourceIndex: points.count,
                        seriesID: String(seriesIndex), seriesLabel: props["name"]?.string ?? "",
                        label: String(index + 1), value: point["y"]?.number, x: point["x"]?.number))
                }
            }
        case .bar, .line, .area, .horizontalBar:
            for (seriesIndex, item) in (properties["series"]?.array ?? []).enumerated() {
                let props = item.object?["props"]?.object ?? [:]
                for (index, value) in (props["values"]?.array ?? []).enumerated() {
                    points.append(.init(id: "\(seriesIndex)/\(index)", sourceIndex: points.count,
                        seriesID: String(seriesIndex), seriesLabel: props["category"]?.string ?? "",
                        label: Self.sourceLabel(labels.indices.contains(index) ? labels[index] : nil,
                                                ordinal: index + 1),
                        value: value.number))
                }
            }
        }
        self.init(kind: kind, points: points, hiddenGroupIDs: hiddenGroupIDs)
    }

    private static func sourceLabel(_ value: PresentationValue?, ordinal: Int) -> String {
        switch value {
        case .string(let text): return text
        case .number(let number) where number.isFinite: return String(number)
        case .bool(let flag): return String(flag)
        default: return String(ordinal)
        }
    }
}
