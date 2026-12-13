import HanlinLocalization
#if canImport(SwiftUI) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import Foundation
import HanlinPresentationKit

/// Data projection only. The original OpenUI evaluator supplies all properties.
/// Partial or unsupported numeric data retains its complete native data table;
/// it never becomes a sample series or a fabricated zero.
struct NativeOpenUIPolarChartData {
    enum Kind: String {
        case radar = "RadarChart"
        case radial = "RadialChart"
    }

    struct Series: Identifiable {
        let id: Int
        let name: String
        let values: [PresentationValue]
    }

    struct Row: Identifiable {
        let id: Int
        let label: String
        let values: [PresentationValue?]
    }

    let kind: Kind
    let labels: [PresentationValue]
    let series: [Series]
    let validSeriesShape: Bool

    init(kind: Kind, properties: [String: PresentationValue]) {
        self.kind = kind
        labels = properties["labels"]?.array ?? []
        if kind == .radial {
            series = [.init(id: 0, name: "", values: properties["values"]?.array ?? [])]
            validSeriesShape = properties["values"]?.array != nil
        } else {
            let items = properties["series"]?.array ?? []
            series = items.enumerated().map { index, item in
                let props = item.object?["props"]?.object ?? [:]
                return .init(id: index, name: props["category"]?.string ?? "",
                             values: props["values"]?.array ?? [])
            }
            validSeriesShape = properties["series"]?.array != nil && items.allSatisfy {
                $0.object?["typeName"]?.string == "Series" &&
                $0.object?["props"]?.object?["category"]?.string != nil &&
                $0.object?["props"]?.object?["values"]?.array != nil
            }
        }
    }

    var isEmpty: Bool {
        labels.isEmpty && series.allSatisfy { $0.values.isEmpty }
    }

    var canPlot: Bool {
        guard validSeriesShape, !labels.isEmpty, !series.isEmpty,
              labels.allSatisfy({ $0.string != nil }),
              series.allSatisfy({ $0.values.count == labels.count &&
                  $0.values.allSatisfy { value in
                      guard let number = value.number else { return false }
                      return number.isFinite && number >= 0
                  }
              }) else { return false }
        if kind == .radar {
            return labels.count >= 3 && Set(series.map(\.name)).count == series.count
        }
        return true
    }

    var rows: [Row] {
        let count = max(labels.count, series.map { $0.values.count }.max() ?? 0)
        return (0..<count).map { index in
            .init(id: index, label: labels.indices.contains(index) ? labels[index].displayText : "",
                  values: series.map { $0.values.indices.contains(index) ? $0.values[index] : nil })
        }
    }

    /// Changes to values preserve the user's local legend choices. A different
    /// set of axes/series resets only that presentation state, never form state.
    var identity: [String] { [kind.rawValue] + labels.map(\.displayText) + series.map(\.name) }

    func radarMaximum(excluding hidden: Set<Int>) -> Double {
        series.filter { !hidden.contains($0.id) }.flatMap(\.values)
            .compactMap(\.number).filter(\.isFinite).max() ?? 0
    }

    func radialFractions(excluding hidden: Set<Int>) -> [(index: Int, fraction: Double)] {
        guard canPlot, kind == .radial else { return [] }
        let values = series[0].values
        let indices = values.indices.filter { !hidden.contains($0) }
        let maximum = indices.compactMap { values[$0].number }.max() ?? 0
        return indices.map { ($0, maximum > 0 ? (values[$0].number ?? 0) / maximum : 0) }
    }

    /// Use the view's actual locale and preserve finite magnitudes. Scientific
    /// notation bounds the text length outside the ordinary decimal range.
    /// Missing and nonnumeric values retain their existing representation.
    static func displayValue(_ value: PresentationValue?, locale: Locale) -> String {
        guard let value else { return "—" }
        guard let number = value.number, number.isFinite else { return value.displayText }
        var style = FloatingPointFormatStyle<Double>(locale: locale)
            .precision(.significantDigits(1...17))
        let magnitude = abs(number)
        if magnitude > 0 && (magnitude < 0.0001 || magnitude >= 1e12) {
            style = style.notation(.scientific)
        }
        return number.formatted(style)
    }

    static func radarVertices(values: [Double], maximum: Double, size: CGSize) -> [CGPoint] {
        guard !values.isEmpty, values.allSatisfy(\.isFinite),
              maximum.isFinite, size.width.isFinite, size.height.isFinite else { return [] }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = Double(max(0, min(size.width, size.height))) * 0.35
        let scale = maximum > 0 ? maximum : 1
        return values.enumerated().map { index, value in
            let angle = -Double.pi / 2 + Double(index) * 2 * .pi / Double(values.count)
            let distance = value / scale * radius
            return CGPoint(x: center.x + CGFloat(cos(angle) * distance),
                           y: center.y + CGFloat(sin(angle) * distance))
        }
    }
}

/// The chart's local legend is presentation state. It never invokes an OpenUI
/// action, owns a form value, or starts resource work. Original React genui
/// charts disable entrance animation; this native drawing does likewise.
struct NativeOpenUIPolarChart: View {
    let kind: NativeOpenUIPolarChartData.Kind
    let properties: [String: PresentationValue]
    @State private var hidden: Set<Int> = []
    @State private var showsData = true
    @State private var selectedRow: Int?
    let editorialStyle: Bool

    init(kind: NativeOpenUIPolarChartData.Kind, properties: [String:PresentationValue], editorialStyle: Bool = false) {
        self.kind=kind;self.properties=properties;self.editorialStyle=editorialStyle
        _showsData=State(initialValue:!editorialStyle)
    }
    @Environment(\.locale) private var locale

    private var data: NativeOpenUIPolarChartData { .init(kind: kind, properties: properties) }
    private var title: String {
        kind == .radar
            ? String(localized: "Radar chart", table: "OpenUINativeComponents", bundle: HanlinLocalization.bundle)
            : String(localized: "Radial chart", table: "OpenUINativeComponents", bundle: HanlinLocalization.bundle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HanlinControlMetrics.sectionSpacing) {
            Text(title).font(HanlinTypography.headline)
            if data.isEmpty {
                Text(String(localized: "No chart data", table: "OpenUINativeComponents",
                            bundle: HanlinLocalization.bundle))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("openui-native-\(kind.rawValue)-empty")
            } else {
                if data.canPlot {
                    GeometryReader { geometry in
                        ZStack {
                            if kind == .radar { radar(size: geometry.size) }
                            else { radial(size: geometry.size) }
                            Rectangle().fill(.clear).contentShape(Rectangle())
                                .gesture(SpatialTapGesture().onEnded { event in
                                    inspect(event.location,size:geometry.size)
                                }).accessibilityHidden(true)
                            if let selectedRow, let row=data.rows.first(where:{$0.id==selectedRow}) {
                                VStack(alignment:.leading,spacing:3) {
                                    Text(row.label).font(HanlinTypography.caption.weight(.semibold))
                                    ForEach(data.series.filter { kind == .radial || !hidden.contains($0.id) }) { series in
                                        if row.values.indices.contains(series.id) {
                                            Text((kind == .radar ? series.name+": " : "") +
                                                 NativeOpenUIPolarChartData.displayValue(row.values[series.id],locale:locale))
                                                .font(HanlinTypography.caption).monospacedDigit()
                                        }
                                    }
                                }.padding(8).background(.regularMaterial,in:RoundedRectangle(cornerRadius:8))
                                  .position(x:geometry.size.width/2,y:geometry.size.height/2)
                                  .accessibilityElement(children:.combine)
                                  .accessibilityIdentifier("hanlin-polar-inspected-value")
                                  .allowsHitTesting(false)
                            }
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 360)
                    .transaction { $0.animation = nil }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(title))
                    .accessibilityIdentifier("openui-native-\(kind.rawValue)-plot")
                    legend
                } else {
                    Text(String(localized: "These values are shown as data because this chart cannot plot them.",
                                table: "OpenUINativeComponents", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.callout).foregroundStyle(.secondary)
                        .accessibilityIdentifier("openui-native-\(kind.rawValue)-data-fallback")
                }
                DisclosureGroup(isExpanded: $showsData) {
                    dataTable
                } label: {
                    Text(String(localized: "Chart data", table: "OpenUINativeComponents",
                                bundle: HanlinLocalization.bundle))
                }
                .accessibilityIdentifier("openui-native-\(kind.rawValue)-data")
            }
        }
        .onChange(of: data.identity) { _, _ in hidden.removeAll();selectedRow=nil }
    }

    private func inspect(_ location: CGPoint, size: CGSize) {
        let center=CGPoint(x:size.width/2,y:size.height/2)
        let dx=location.x-center.x,dy=location.y-center.y
        let distance=hypot(dx,dy)
        guard distance.isFinite,distance>8 else { selectedRow=nil;return }
        if kind == .radar {
            let count=data.labels.count
            guard count>0 else {return}
            let angle=atan2(dy,dx)+Double.pi/2
            let unit=Double.pi*2/Double(count)
            let idx=((Int((angle/unit).rounded())%count)+count)%count
            selectedRow=idx
        } else {
            let rings=data.radialFractions(excluding:hidden)
            guard !rings.isEmpty else{return}
            let radius=min(size.width,size.height)*0.42
            let inner=radius*0.25,thickness=(radius-inner)/CGFloat(rings.count)
            guard distance>=inner-thickness/2,distance<=radius+thickness/2 else {selectedRow=nil;return}
            let index=min(rings.count-1,max(0,Int((distance-inner)/thickness)))
            selectedRow=rings[index].index
        }
    }

    @ViewBuilder private func radar(size: CGSize) -> some View {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let axes = NativeOpenUIPolarChartData.radarVertices(
            values: Array(repeating: 1, count: data.labels.count), maximum: 1, size: size)
        ZStack {
            ForEach(1...4, id: \.self) { level in
                polygon(NativeOpenUIPolarChartData.radarVertices(
                    values: Array(repeating: Double(level) / 4, count: data.labels.count),
                    maximum: 1, size: size))
                    .stroke(.secondary.opacity(0.25), lineWidth: 1)
            }
            ForEach(Array(axes.enumerated()), id: \.offset) { index, point in
                Path { path in path.move(to: center); path.addLine(to: point) }
                    .stroke(.secondary.opacity(0.25), lineWidth: 1)
                Text(String(index + 1)).font(HanlinTypography.caption)
                    .position(x: center.x + (point.x - center.x) * 1.15,
                              y: center.y + (point.y - center.y) * 1.15)
            }
            ForEach(data.series.filter { !hidden.contains($0.id) }) { series in
                let points = NativeOpenUIPolarChartData.radarVertices(
                    values: series.values.compactMap(\.number),
                    maximum: data.radarMaximum(excluding: hidden), size: size)
                polygon(points).fill(color(series.id).opacity(0.12))
                polygon(points).stroke(color(series.id), lineWidth: 2)
                ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                    Circle().fill(color(series.id)).frame(width: 5, height: 5).position(point)
                }
            }
        }
    }

    @ViewBuilder private func radial(size: CGSize) -> some View {
        let rings = data.radialFractions(excluding: hidden)
        let radius = max(0, min(size.width, size.height)) * 0.42
        let inner = radius * 0.25
        let thickness = (radius - inner) / CGFloat(max(rings.count, 1))
        ZStack {
            ForEach(rings.indices, id: \.self) { offset in
                let ring = rings[offset]
                let diameter = (inner + (CGFloat(offset) + 0.5) * thickness) * 2
                Circle().stroke(.secondary.opacity(0.12), lineWidth: max(1, thickness * 0.72))
                    .frame(width: diameter, height: diameter)
                Circle().trim(from: 0, to: CGFloat(ring.fraction))
                    .stroke(color(ring.index), style: StrokeStyle(lineWidth: max(1, thickness * 0.72),
                                                                 lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: diameter, height: diameter)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            if kind == .radar {
                ForEach(data.series) { series in
                    legendButton(index: series.id, label: series.name)
                }
            } else {
                ForEach(data.rows) { row in
                    let value = row.values.first ?? nil
                    legendButton(index: row.id, label: row.label,
                                 value: value.map { NativeOpenUIPolarChartData.displayValue($0, locale: locale) })
                }
            }
        }
    }

    private func legendButton(index: Int, label: String, value: String? = nil) -> some View {
        Button {
            if hidden.contains(index) { hidden.remove(index) }
            else { hidden.insert(index) }
        } label: {
            HStack {
                Image(systemName: hidden.contains(index) ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(color(index))
                Text(label).multilineTextAlignment(.leading)
                if let value { Spacer(minLength: 8); Text(value).monospacedDigit() }
            }
            .frame(maxWidth: .infinity, minHeight: HanlinControlMetrics.minimumHitTarget, alignment: .leading)
        }
        .buttonStyle(.borderless)
        .accessibilityValue(hidden.contains(index)
            ? String(localized: "Hidden", table: "OpenUINativeComponents", bundle: HanlinLocalization.bundle)
            : String(localized: "Visible", table: "OpenUINativeComponents", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("openui-native-\(kind.rawValue)-series-\(index)")
    }

    private var dataTable: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text(String(localized: "Category", table: "OpenUINativeComponents",
                                bundle: HanlinLocalization.bundle)).fontWeight(.semibold)
                    ForEach(data.series) { series in
                        Text(kind == .radial
                            ? String(localized: "Value", table: "OpenUINativeComponents",
                                     bundle: HanlinLocalization.bundle)
                            : series.name).fontWeight(.semibold)
                    }
                }
                ForEach(data.rows) { row in
                    GridRow {
                        Text(kind == .radar ? "\(row.id + 1). \(row.label)" : row.label)
                        ForEach(data.series) { series in
                            let displayedValue = NativeOpenUIPolarChartData.displayValue(row.values[series.id], locale: locale)
                            let seriesLabel = kind == .radial
                                ? String(localized: "Value", table: "OpenUINativeComponents",
                                         bundle: HanlinLocalization.bundle)
                                : series.name
                            Text(displayedValue).monospacedDigit()
                                .accessibilityLabel(Text("\(row.label), \(seriesLabel)"))
                                .accessibilityValue(Text(displayedValue))
                                .accessibilityIdentifier("openui-native-\(kind.rawValue)-value-\(row.id)-\(series.id)")
                        }
                    }
                }
            }
            .font(HanlinTypography.callout)
            .textSelection(.enabled)
            .padding(.top, 8)
        }
        .accessibilityElement(children: .contain)
    }

    private func polygon(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
            path.closeSubpath()
        }
    }

    private func color(_ index: Int) -> Color {
        let colors: [Color] = [.accentColor, .orange, .green, .purple, .cyan, .pink, .indigo]
        return colors[index % colors.count]
    }
}
#endif
