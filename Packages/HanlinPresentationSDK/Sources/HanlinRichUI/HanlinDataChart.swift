#if canImport(SwiftUI) && canImport(Charts)
import SwiftUI
import Charts
#if os(iOS)
import UIKit
#endif
import HanlinLocalization
import HanlinPresentationKit

/// One shared native chart for the original OpenUI branch and typed A2UI
/// adapters. The caller owns source identity and any sanctioned action.
/// Selection and filters are local unless an explicit selection binding or
/// callback is supplied. A stream/replay/filter update never calls that callback.
@MainActor
public struct HanlinDataChart: View {
    private let kind: HanlinDataChartKind
    private let sourcePoints: [HanlinDataChartPoint]
    private let title: String
    private let height: Double
    private let isDonut: Bool
    private let editorialStyle: Bool
    private let xLabel: String
    private let yLabel: String
    private let selection: Binding<String?>?
    private let onSelectPoint: ((HanlinDataChartPoint?) -> Void)?
    @State private var localSelection: String?
    @State private var hiddenGroupIDs: Set<String> = []
    @State private var inspectedCategory: String?
    @State private var isDataExpanded = false
    @State private var presentsExpanded = false
    @State private var comparisonCategory: String?
    private let allowsExpansion: Bool

    public init(kind: HanlinDataChartKind, points: [HanlinDataChartPoint],
                title: String = "", height: Double = 220, isDonut: Bool = false,
                selection: Binding<String?>? = nil,
                onSelectPoint: ((HanlinDataChartPoint?) -> Void)? = nil,
                editorialStyle: Bool = false, xLabel: String = "", yLabel: String = "") {
        self.init(kind: kind, points: points, title: title, height: height, isDonut: isDonut,
                  selection: selection, onSelectPoint: onSelectPoint, editorialStyle: editorialStyle,
                  xLabel: xLabel, yLabel: yLabel, allowsExpansion: true)
    }

    public init(kind: HanlinDataChartKind, points: [HanlinDataChartPoint],
                title: String = "", height: Double = 220, isDonut: Bool = false,
                selection: Binding<String?>? = nil,
                onSelectPoint: ((HanlinDataChartPoint?) -> Void)? = nil,
                editorialStyle: Bool = false, xLabel: String = "", yLabel: String = "", allowsExpansion: Bool) {
        self.kind = kind
        self.sourcePoints = points
        self.title = title
        // Bound only the view's geometry, never the source data or point count.
        self.height = height.isFinite && height > 0 ? min(640, max(120, height)) : 220
        self.isDonut = isDonut
        self.editorialStyle = editorialStyle
        self.xLabel = xLabel
        self.yLabel = yLabel
        self.allowsExpansion = allowsExpansion
        self.selection = selection
        self.onSelectPoint = onSelectPoint
    }

    private var selectedID: String? {
        if let selection { return selection.wrappedValue }
        return localSelection
    }

    public var body: some View {
        let projection = HanlinDataChartProjection(kind: kind, points: sourcePoints,
                                                   hiddenGroupIDs: hiddenGroupIDs)
        VStack(alignment: .leading, spacing: 12) {
            if editorialStyle {
                editorialContent(projection)
            } else {
            if !title.isEmpty || projection.groups.count > 1 {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        if !title.isEmpty { Text(title).font(HanlinTypography.headline) }
                        Spacer(minLength: 8)
                        filterMenu(projection)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        if !title.isEmpty { Text(title).font(HanlinTypography.headline) }
                        filterMenu(projection)
                    }
                }
            }
            if projection.rejectedPointCount > 0 {
                Text(String(format: chartString("%d values could not be displayed."),
                            projection.rejectedPointCount))
                    .font(HanlinTypography.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-data-chart-invalid-values")
            }
            if projection.points.isEmpty || (kind == .pie && projection.pieTotal == 0) {
                Text(chartString("No chart values to display."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .accessibilityIdentifier("hanlin-data-chart-empty")
            } else {
                plottedChart(projection)
            }
            if let point = projection.point(id: selectedID) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(selectionDescription(point)).textSelection(.enabled)
                    Button { choose(nil, in: projection) } label: {
                        Text(chartString("Clear chart selection")).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("hanlin-data-chart-clear-selection")
                }
                .accessibilityElement(children: .contain)
            }
            if let inspectedCategory,
               !projection.selectionCandidates(category: inspectedCategory).isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(format: chartString("Choose a value in %@."), inspectedCategory))
                        .font(HanlinTypography.caption)
                    Button { self.inspectedCategory = nil } label: {
                        Text(chartString("Show all chart data")).frame(minHeight: 44)
                    }
                }
            }
            DisclosureGroup(isExpanded: $isDataExpanded) {
                dataTable(projection)
            } label: {
                Text(chartString("Chart data")).frame(minHeight: 44)
            }
            .accessibilityIdentifier("hanlin-data-chart-data")
            }
        }
        .sheet(isPresented: $presentsExpanded) {
            NavigationStack {
                ScrollView {
                    HanlinDataChart(kind: kind, points: sourcePoints, title: title,
                        height: 380, isDonut: isDonut,
                        selection: Binding(get: { selectedID }, set: {
                            let p = HanlinDataChartProjection(kind: kind, points: sourcePoints)
                            choose($0, in: p)
                        }), editorialStyle: true, xLabel: xLabel, yLabel: yLabel, allowsExpansion: false)
                    .padding()
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { presentsExpanded = false } label: {
                            Image(systemName: "xmark").accessibilityLabel(Text("Close", bundle: HanlinLocalization.bundle))
                        }.accessibilityIdentifier("hanlin-chart-expanded-close")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title.isEmpty ? chartString("Data chart") : title)
        .accessibilityIdentifier("hanlin-data-chart")
    }

    @ViewBuilder private func editorialContent(_ projection: HanlinDataChartProjection) -> some View {
        if !title.isEmpty || allowsExpansion {
            HStack {
                if !title.isEmpty { Text(title).font(HanlinTypography.headline) }
                Spacer(minLength: 8)
                if allowsExpansion {
                    Button { presentsExpanded = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            .frame(minWidth: 36, minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Expand chart", bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("hanlin-chart-expand")
                }
            }
        }
        if projection.rejectedPointCount > 0 {
            Text(String(format: chartString("%d values could not be displayed."), projection.rejectedPointCount))
                .font(HanlinTypography.caption).foregroundStyle(.secondary)
        }
        if projection.points.isEmpty || (kind == .pie && projection.pieTotal == 0) {
            Text(chartString("No chart values to display.")).foregroundStyle(.secondary)
        } else if kind == .horizontalBar && projection.groups.count == 1 &&
                    projection.points.allSatisfy({ ($0.value ?? -1) >= 0 }),
                  let largest = projection.points.compactMap(\.value).max(), largest > 0 {
            // Native system progress tracks, scaled against the largest actual
            // source value. Preserve the supplied order and exact values.
            VStack(alignment: .leading, spacing: 18) {
                ForEach(projection.points) { point in
                    if let value = point.value {
                        Button {
                            comparisonCategory = nil
                            choose(point.id, in: projection)
                        } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(point.label).font(HanlinTypography.body.weight(.medium))
                                Spacer(minLength: 8)
                                Text(formattedValue(value, unit: yLabel))
                                    .font(HanlinTypography.body).monospacedDigit()
                            }
                            ProgressView(value: value, total: largest)
                                .progressViewStyle(.linear).tint(Color.accentColor.opacity(0.7))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(.primary)
                        .opacity(selectedID == nil || selectedID == point.id ? 1 : 0.6)
                        .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("hanlin-chart-rank-" + point.id)
                    }
                }
            }.accessibilityIdentifier("hanlin-editorial-ranked-values")
        } else {
            plottedChart(projection)
                .chartLegend(projection.groups.count > 1 ? .visible : .hidden)
                .chartXAxisLabel(xLabel)
                .chartYAxisLabel(yLabel)
            if kind == .pie {
                // Keep exact proportions visible alongside the original chart,
                // without requiring interaction to retrieve each value.
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(projection.points) { point in
                        if let value = point.value {
                            Button { choose(point.id, in: projection) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(point.label).font(HanlinTypography.subheadline)
                                    Spacer()
                                    Text(formattedValue(value, unit: yLabel)).font(HanlinTypography.subheadline.weight(.medium))
                                }.foregroundStyle(.primary)
                            }.buttonStyle(.plain)
                            .accessibilityIdentifier("hanlin-chart-sector-" + point.id)
                        }
                    }
                }
            }
        }
        // Local inspection occupies a fixed single row once selected, rather
        // than appending a dashboard or issuing a model action. Plot tooltip
        // is drawn in the chart overlay and never affects its geometry.
        if kind == .horizontalBar, let p = projection.point(id: selectedID) {
            Text(selectionDescription(p)).font(HanlinTypography.caption)
                .foregroundStyle(.secondary).accessibilityIdentifier("hanlin-chart-inspected-value")
        }
    }

    private func formattedValue(_ value: Double, unit: String) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        return unit.isEmpty ? number : number + " " + unit
    }

    @ViewBuilder private func filterMenu(_ projection: HanlinDataChartProjection) -> some View {
        if projection.groups.count > 1 {
            Menu {
                Button(chartString("Show all chart series")) { hiddenGroupIDs = [] }
                ForEach(Array(projection.groups.enumerated()), id: \.element.id) { ordinal, group in
                    Toggle(isOn: Binding(
                        get: { !hiddenGroupIDs.contains(group.id) },
                        set: { shown in
                            if shown { hiddenGroupIDs.remove(group.id) }
                            else { hiddenGroupIDs.insert(group.id) }
                        })) {
                        Text(group.label.isEmpty
                             ? String(format: chartString("Series %d"), ordinal + 1)
                             : group.label)
                    }
                }
            } label: {
                Label(chartString("Filter chart data"), systemImage: "line.3.horizontal.decrease")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("hanlin-data-chart-filter")
        }
    }

    @ViewBuilder private func plottedChart(_ projection: HanlinDataChartProjection) -> some View {
        if kind == .pie {
            baseChart(projection)
                .chartAngleSelection(value: Binding<Double?>(
                    get: { projection.pieSelectionValue(forID: selectedID) },
                    set: { amount in
                        if let point = projection.point(atPieValue: amount) {
                            choose(point.id, in: projection)
                        }
                    }))
                .overlay(alignment: .topTrailing) {
                    if editorialStyle, let p = projection.point(id: selectedID) {
                        Text(selectionDescription(p)).font(HanlinTypography.caption)
                            .padding(6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityIdentifier("hanlin-chart-inspected-value")
                            .allowsHitTesting(false)
                    }
                }
        } else {
            baseChart(projection)
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        Rectangle().fill(.clear).contentShape(Rectangle())
                            // A tap does not acquire the enclosing chat's drag/scroll.
                            .gesture(SpatialTapGesture().onEnded { event in
                                inspect(event.location, proxy: proxy, geometry: geometry, projection: projection)
                            })
                            .modifier(HanlinChartHorizontalInspection(
                                isEnabled: kind == .line || kind == .area || kind == .scatter,
                                inspect: { location in
                                    inspect(location, proxy: proxy, geometry: geometry, projection: projection)
                                }))
                            .overlay(alignment: .topLeading) {
                                if editorialStyle, let point = projection.point(id: selectedID),
                                   let anchor = proxy.plotFrame {
                                    inspectionOverlay(point, projection: projection, proxy: proxy,
                                                      frame: geometry[anchor], available: geometry.size)
                                }
                            }
                    }
                }
        }
    }

    private func inspect(_ location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy,
                         projection: HanlinDataChartProjection) {
        guard let anchor = proxy.plotFrame else { return }
        let frame = geometry[anchor]
        guard frame.contains(location) else { return }
        let local = CGPoint(x: location.x - frame.minX, y: location.y - frame.minY)
        if kind == .bar || kind == .horizontalBar || kind == .area || (editorialStyle && kind == .line) {
            let category: String? = kind == .horizontalBar
                ? proxy.value(atY: local.y, as: String.self) : proxy.value(atX: local.x, as: String.self)
            guard let category else { return }
            let candidates = projection.selectionCandidates(category: category)
            guard let first = candidates.first else { return }
            inspectedCategory = category
            if editorialStyle {
                comparisonCategory = category
                choose(first.id, in: projection)
            } else if candidates.count == 1 {
                choose(first.id, in: projection)
            } else { isDataExpanded = true }
        } else if let point = nearestPoint(to: local, proxy: proxy, points: projection.points) {
            inspectedCategory = nil; comparisonCategory = nil
            choose(point.id, in: projection)
        }
    }

    @ViewBuilder private func inspectionOverlay(_ point: HanlinDataChartPoint,
        projection: HanlinDataChartProjection, proxy: ChartProxy, frame: CGRect, available: CGSize) -> some View {
        let values = kind == .scatter ? [point] : projection.selectionCandidates(category: point.label)
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 4) {
                Text(point.label).font(HanlinTypography.caption.weight(.semibold))
                ForEach(values.prefix(6)) { p in
                    if let value = p.value {
                        Text((p.seriesLabel.isEmpty ? "" : p.seriesLabel + ": ") + formattedValue(value, unit: yLabel))
                            .font(HanlinTypography.caption).monospacedDigit()
                    }
                }
                if values.count > 6 { Text("+\(values.count - 6)").font(.caption2) }
            }
            .padding(8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
            .frame(maxWidth: min(184, max(80, available.width - 12)))
            .position(x: available.width / 2,
                      y: max(36, min(frame.minY + 36 + CGFloat(min(values.count,6))*7, frame.maxY - 28)))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("hanlin-chart-inspected-value")
        }.allowsHitTesting(false)
    }

    private func baseChart(_ projection: HanlinDataChartProjection) -> some View {
        let visibleSelection = projection.point(id: selectedID)?.id
        return Chart {
            ForEach(projection.points) { point in
                mark(point)
                    .opacity(kind == .line || kind == .area || visibleSelection == nil || visibleSelection == point.id ? 1 : 0.45)
                    .accessibilityLabel(Text(selectionDescription(point)))
            }
            if editorialStyle, kind != .pie, let point = projection.point(id: selectedID), let value = point.value {
                // Both the data and selection marker share the same chart
                // coordinate system, including RTL categorical axis reversal.
                if kind == .horizontalBar {
                    RuleMark(y: .value(chartString("Category"), point.label))
                        .foregroundStyle(Color.secondary.opacity(0.65))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4,3]))
                        .accessibilityHidden(true)
                } else if kind == .scatter {
                    if let x = point.x {
                        RuleMark(x: .value("X", x))
                            .foregroundStyle(Color.secondary.opacity(0.65))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4,3]))
                            .accessibilityHidden(true)
                        PointMark(x: .value("X",x), y: .value("Y",value))
                            .foregroundStyle(Color.accentColor).symbolSize(48)
                            .accessibilityHidden(true)
                    }
                } else {
                    RuleMark(x: .value(chartString("Category"), point.label))
                        .foregroundStyle(Color.secondary.opacity(0.65))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4,3]))
                        .accessibilityHidden(true)
                    if kind == .line || kind == .area {
                        PointMark(x: .value(chartString("Category"), point.label),
                                  y: .value(chartString("Value"), value))
                            .foregroundStyle(Color.accentColor).symbolSize(48)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .chartForegroundStyleScale(domain: colorDomain(projection))
        .frame(height: height)
        .accessibilityIdentifier("hanlin-data-chart-plot")
    }

    @ChartContentBuilder private func mark(_ point: HanlinDataChartPoint) -> some ChartContent {
        if let value = point.value {
            switch kind {
            case .pie:
                SectorMark(angle: .value(chartString("Value"), value),
                           innerRadius: .ratio(isDonut ? 0.6 : 0))
                    .foregroundStyle(by: .value(chartString("Category"), point.label))
            case .scatter:
                if let x = point.x {
                    PointMark(x: .value("X", x), y: .value("Y", value))
                        .foregroundStyle(by: .value(chartString("Series"), point.seriesLabel))
                }
            case .horizontalBar:
                BarMark(x: .value(chartString("Value"), value),
                        y: .value(chartString("Category"), point.label))
                    .foregroundStyle(by: .value(chartString("Series"), point.seriesLabel))
            case .line:
                LineMark(x: .value(chartString("Category"), point.label),
                         y: .value(chartString("Value"), value),
                         series: .value(chartString("Series"), point.seriesID))
                    .foregroundStyle(by: .value(chartString("Series"), point.seriesLabel))
            case .area:
                AreaMark(x: .value(chartString("Category"), point.label),
                         y: .value(chartString("Value"), value),
                         series: .value(chartString("Series"), point.seriesID))
                    .foregroundStyle(by: .value(chartString("Series"), point.seriesLabel))
            case .bar:
                if editorialStyle {
                    BarMark(x: .value(chartString("Category"), point.label),
                            y: .value(chartString("Value"), value))
                        .cornerRadius(5)
                        .foregroundStyle(by: .value(chartString("Series"), point.seriesLabel))
                        .annotation(position: value >= 0 ? .top : .bottom, spacing: 4) {
                            Text(formattedValue(value, unit: yLabel))
                                .font(HanlinTypography.caption2.weight(.medium))
                                .monospacedDigit().foregroundStyle(.primary)
                        }
                } else {
                    BarMark(x: .value(chartString("Category"), point.label),
                            y: .value(chartString("Value"), value))
                        .foregroundStyle(by: .value(chartString("Series"), point.seriesLabel))
                }
            }
        }
    }

    private func colorDomain(_ projection: HanlinDataChartProjection) -> [String] {
        var seen: Set<String> = []
        // Include hidden groups so a local filter does not reassign colors.
        return projection.groups.compactMap { seen.insert($0.label).inserted ? $0.label : nil }
    }

    private func nearestPoint(to location: CGPoint, proxy: ChartProxy,
                              points: [HanlinDataChartPoint]) -> HanlinDataChartPoint? {
        var nearest: HanlinDataChartPoint?
        var distance = Double.infinity
        for point in points {
            guard let value = point.value else { continue }
            let position: CGPoint?
            switch kind {
            case .horizontalBar, .bar, .area:
                position = nil
            case .scatter:
                position = point.x.flatMap { proxy.position(for: (x: $0, y: value)) }
            case .line:
                position = proxy.position(for: (x: point.label, y: value))
            case .pie:
                position = nil
            }
            guard let position, position.x.isFinite, position.y.isFinite else { continue }
            let dx = Double(position.x - location.x), dy = Double(position.y - location.y)
            let candidate = dx * dx + dy * dy
            if candidate < distance {
                distance = candidate
                nearest = point
            }
        }
        return nearest
    }

    private func choose(_ id: String?, in projection: HanlinDataChartProjection) {
        let point = projection.point(id: id)
        guard id == nil || point != nil, selectedID != id else { return }
        if let selection { selection.wrappedValue = id }
        else { localSelection = id }
        onSelectPoint?(point)
    }

    private func dataTable(_ projection: HanlinDataChartProjection) -> some View {
        var columns: [HanlinDataTableColumn] = [
            .init(id: "label", title: chartString("Category"), sourceIndex: 0),
            .init(id: "series", title: chartString("Series"), sourceIndex: 1)
        ]
        if kind == .scatter { columns.append(.init(id: "x", title: "X", sourceIndex: 2)) }
        columns.append(.init(id: "value", title: kind == .scatter ? "Y" : chartString("Value"),
                             sourceIndex: kind == .scatter ? 3 : 2))
        let inspected = inspectedCategory.map { projection.selectionCandidates(category: $0) } ?? []
        let tablePoints = inspected.isEmpty ? projection.points : inspected
        let rows = tablePoints.map { point in
            var cells: [HanlinDataTableCell] = [
                .init(.string(point.label)), .init(.string(point.seriesLabel))
            ]
            if kind == .scatter { cells.append(point.x.map { .init(.number($0)) } ?? .empty) }
            cells.append(point.value.map { .init(.number($0)) } ?? .empty)
            return HanlinDataTableRow(id: point.id, sourceIndex: point.sourceIndex, cells: cells)
        }
        let pointByID = Dictionary(uniqueKeysWithValues: projection.points.map { ($0.id, $0) })
        return HanlinDataTable(columns: columns, rows: rows, selectedRowID: selectedID,
                               onSelectRow: { choose($0.id, in: projection) }) { row, column in
            if let point = pointByID[row.id] {
                switch column.id {
                case "label": Text(point.label)
                case "series": Text(point.seriesLabel)
                case "x": Text(point.x.map { String($0) } ?? "")
                default: Text(point.value.map { String($0) } ?? "")
                }
            }
        }
    }

    private func selectionDescription(_ point: HanlinDataChartPoint) -> String {
        var pieces = [point.label]
        if !point.seriesLabel.isEmpty { pieces.append(point.seriesLabel) }
        if kind == .scatter, let x = point.x { pieces.append("X: \(x)") }
        if let value = point.value { pieces.append("\(chartString("Value")): \(value)") }
        return pieces.joined(separator: ", ")
    }
}

private func chartString(_ key: String) -> String {
    String(localized: String.LocalizationValue(key), table: "DataChart",
           bundle: HanlinLocalization.bundle)
}

/// Reject a vertical pan before recognition. Ignoring its onChanged callback
/// is too late: a SwiftUI DragGesture has already acquired the transcript drag.
private struct HanlinChartHorizontalInspection: ViewModifier {
    let isEnabled: Bool
    let inspect: (CGPoint) -> Void

    @ViewBuilder func body(content: Content) -> some View {
        #if os(iOS)
        if isEnabled {
            content.gesture(HanlinChartHorizontalPan(inspect: inspect))
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if os(iOS)
struct HanlinChartHorizontalPan: UIGestureRecognizerRepresentable {
    let inspect: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        // UIKit's recognizer view can differ from the SwiftUI chart overlay.
        // The original ChartProxy must receive that overlay's local coordinates.
        inspect(context.converter.localLocation)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let translation = pan.translation(in: pan.view)
            return abs(translation.x) > abs(translation.y) * 1.3
        }
    }
}
#endif
#endif
