import Foundation

/// Display preferences only. Hosts own persistence and account/root/list scoping;
/// changing these values never emits a task action or changes the task snapshot.
public struct TaskWorkspacePresentationState: Codable, Equatable, Sendable {
    /// IDs remain here when a lane is temporarily absent or filtered out.
    public var collapsedLaneIDs: Set<String>
    public var timelineViewport: TaskTimelineViewport
    public var calendarPresentation: TaskCalendarPresentationState

    public init(collapsedLaneIDs: Set<String> = [],
                timelineViewport: TaskTimelineViewport = .init(),
                calendarPresentation: TaskCalendarPresentationState = .init()) {
        self.collapsedLaneIDs = collapsedLaneIDs
        self.timelineViewport = timelineViewport
        self.calendarPresentation = calendarPresentation
    }

    private enum CodingKeys: String, CodingKey {
        case collapsedLaneIDs, timelineViewport, calendarPresentation
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        collapsedLaneIDs = try values.decodeIfPresent(Set<String>.self, forKey: .collapsedLaneIDs) ?? []
        timelineViewport = try values.decodeIfPresent(TaskTimelineViewport.self, forKey: .timelineViewport) ?? .init()
        calendarPresentation = try values.decodeIfPresent(TaskCalendarPresentationState.self, forKey: .calendarPresentation) ?? .init()
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(collapsedLaneIDs.sorted(), forKey: .collapsedLaneIDs)
        try values.encode(timelineViewport, forKey: .timelineViewport)
        try values.encode(calendarPresentation, forKey: .calendarPresentation)
    }
}

/// A zoom relative to the current task date range. A nil center follows that
/// range; zoom 1 shows the complete range. Consumers also validate mutable values.
public struct TaskTimelineViewport: Codable, Equatable, Sendable {
    public var zoom: Double
    public var centerDate: Date?

    public init(zoom: Double = 1, centerDate: Date? = nil) {
        self.zoom = Self.validZoom(zoom)
        self.centerDate = centerDate.flatMap {
            $0.timeIntervalSinceReferenceDate.isFinite ? $0 : nil
        }
    }

    static func validZoom(_ value: Double) -> Double {
        value.isFinite ? min(16, max(1, value)) : 1
    }

    private enum CodingKeys: String, CodingKey { case zoom, centerDate }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(zoom: try values.decodeIfPresent(Double.self, forKey: .zoom) ?? 1,
                  centerDate: try values.decodeIfPresent(Date.self, forKey: .centerDate))
    }

    public func encode(to encoder: Encoder) throws {
        let valid = Self(zoom: zoom, centerDate: centerDate)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(valid.zoom, forKey: .zoom)
        try values.encodeIfPresent(valid.centerDate, forKey: .centerDate)
    }
}

/// Geometry is expressed in dates, independently of screen direction. The chart
/// proxy supplies the date under the pinch anchor in both LTR and RTL.
enum TaskTimelineGeometry {
    static func fullDomain(dates: [Date], fallback: Date) -> ClosedRange<Date> {
        let lower = Date.distantPast.timeIntervalSinceReferenceDate
        let upper = Date.distantFuture.timeIntervalSinceReferenceDate
        let valid = dates.map(\.timeIntervalSinceReferenceDate)
            .filter { $0.isFinite && $0 >= lower && $0 <= upper }
        let proposed = fallback.timeIntervalSinceReferenceDate
        let safeFallback = proposed.isFinite ? min(upper, max(lower, proposed)) : 0
        let low = max(lower, (valid.min() ?? safeFallback) - 43_200)
        let high = min(upper, (valid.max() ?? safeFallback) + 86_400)
        return Date(timeIntervalSinceReferenceDate: low)...Date(timeIntervalSinceReferenceDate: high)
    }

    static func normalized(_ viewport: TaskTimelineViewport,
                           in fullDomain: ClosedRange<Date>) -> TaskTimelineViewport {
        let zoom = TaskTimelineViewport.validZoom(viewport.zoom)
        guard zoom > 1 else { return .init() }
        let low = fullDomain.lowerBound.timeIntervalSinceReferenceDate
        let high = fullDomain.upperBound.timeIntervalSinceReferenceDate
        let half = (high - low) / zoom / 2
        let proposed = viewport.centerDate?.timeIntervalSinceReferenceDate
        let center = proposed.flatMap { $0.isFinite ? $0 : nil } ?? (low + (high - low) / 2)
        return .init(zoom: zoom, centerDate: Date(timeIntervalSinceReferenceDate:
            min(high - half, max(low + half, center))))
    }

    static func visibleDomain(_ viewport: TaskTimelineViewport,
                              in fullDomain: ClosedRange<Date>) -> ClosedRange<Date> {
        let valid = normalized(viewport, in: fullDomain)
        guard valid.zoom > 1, let center = valid.centerDate else { return fullDomain }
        let half = fullDomain.upperBound.timeIntervalSince(fullDomain.lowerBound) / valid.zoom / 2
        return center.addingTimeInterval(-half)...center.addingTimeInterval(half)
    }

    static func zoomed(_ viewport: TaskTimelineViewport, factor: Double,
                       anchorFraction: Double = 0.5,
                       in fullDomain: ClosedRange<Date>) -> TaskTimelineViewport {
        let valid = normalized(viewport, in: fullDomain)
        guard factor.isFinite, factor > 0 else { return valid }
        let zoom = TaskTimelineViewport.validZoom(valid.zoom * min(factor, 16))
        guard zoom > 1 else { return .init() }
        let old = visibleDomain(valid, in: fullDomain)
        let fraction = anchorFraction.isFinite ? min(1, max(0, anchorFraction)) : 0.5
        let anchor = old.lowerBound.addingTimeInterval(
            old.upperBound.timeIntervalSince(old.lowerBound) * fraction)
        let newSpan = fullDomain.upperBound.timeIntervalSince(fullDomain.lowerBound) / zoom
        return normalized(.init(zoom: zoom,
            centerDate: anchor.addingTimeInterval((0.5 - fraction) * newSpan)), in: fullDomain)
    }

    static func shifted(_ viewport: TaskTimelineViewport, by fraction: Double,
                        in fullDomain: ClosedRange<Date>) -> TaskTimelineViewport {
        let valid = normalized(viewport, in: fullDomain)
        guard fraction.isFinite, valid.zoom > 1, let center = valid.centerDate else { return valid }
        let visible = visibleDomain(valid, in: fullDomain)
        let shift = visible.upperBound.timeIntervalSince(visible.lowerBound) * min(1, max(-1, fraction))
        return normalized(.init(zoom: valid.zoom, centerDate: center.addingTimeInterval(shift)),
                          in: fullDomain)
    }
}

/// Synchronize only collapse flags. Card order, canonical values, lane identity
/// and drag ownership remain untouched; preferences for absent lanes survive.
enum TaskBoardCollapse {
    static func applying(_ ids: Set<String>, to columns: [WorkspaceColumn]) -> [WorkspaceColumn] {
        columns.map { column in
            var result = column
            result.isCollapsed = ids.contains(column.id)
            return result
        }
    }

    static func updating(_ ids: Set<String>, from before: [WorkspaceColumn],
                         to after: [WorkspaceColumn]) -> Set<String> {
        let prior = Dictionary(before.map { ($0.id, $0.isCollapsed) }, uniquingKeysWith: { a, _ in a })
        var result = ids
        for column in after {
            guard let old = prior[column.id], old != column.isCollapsed else { continue }
            if column.isCollapsed { result.insert(column.id) }
            else { result.remove(column.id) }
        }
        return result
    }
}
