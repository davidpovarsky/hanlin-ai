import HanlinPlatformContracts
import SwiftUI
import UIKit
import HanlinLocalization

enum HanlinVisionImageText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "VisionImagePresentation", bundle: HanlinLocalization.bundle)
    }
    static func kind(_ kind: String) -> String {
        switch kind {
        case "barcode", "bodyPose", "classification", "face", "handPose", "human",
             "personMask", "rectangle", "saliency", "salientObject", "text":
            value("visionImage.kind." + kind)
        default: kind
        }
    }
    static func crop(_ crop: String) -> String {
        switch crop {
        case "centerCrop", "scaleFit", "scaleFill": value("visionImage.crop." + crop)
        default: crop
        }
    }
}

private struct NativeUIImageIndexedObservation: Identifiable, Sendable {
    let ordinal: Int
    let value: NativeUIImageAnalysis.Observation
    var id: String { value.id }
}

private struct NativeUIImageOverlayOptions: Sendable {
    let selectedID: String?
    let showsBounds: Bool
    let showsCorners: Bool
    let showsPoints: Bool
    let showsLandmarks: Bool
    let showsLabels: Bool
    let differentiateWithoutColor: Bool
    let minimumConfidence: Double
}

@MainActor
struct NativeUIImageAnalysisView: View {
    let analysis: NativeUIImageAnalysis
    let presentationMode: NativeUIPresentationMode
    @Environment(\.nativeUIRetainedFileAccess) private var fileAccess
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @State private var preview: UIImage?
    @State private var previewError: String?
    @State private var loading = false
    @State private var refreshID = UUID()
    @State private var previewDimension = 1_280
    @State private var requestedPreviewDimension = 1_280
    @State private var selectedID: String?
    @State private var minimumConfidence = 0.0
    @State private var showsBounds = true
    @State private var showsCorners = true
    @State private var showsPoints = true
    @State private var showsLandmarks = true
    @State private var showsLabels = true
    @State private var showsRegion = true
    @State private var overlayOpacity = 1.0

    private struct SourceRequest: Hashable, Sendable {
        let file: NativeUIFileReference?
        let source: NativeUIImageAnalysis.Source
        let maximumPixelDimension: Int
        let refreshID: UUID
    }
    private var sourceRequest: SourceRequest {
        .init(file: analysis.sourceFile, source: analysis.source,
              maximumPixelDimension: previewDimension, refreshID: refreshID)
    }
    private func text(_ key: String) -> String { HanlinVisionImageText.value(key) }
    private var visible: [NativeUIImageIndexedObservation] {
        analysis.observations.enumerated().compactMap { index, value in
            (value.confidence ?? 1) >= minimumConfidence ? .init(ordinal: index + 1, value: value) : nil
        }
    }
    private var selection: String? { visible.contains { $0.id == selectedID } ? selectedID : nil }
    private var drawn: [NativeUIImageIndexedObservation] { visible.filter { selection == nil || $0.id == selection } }

    var body: some View {
        Group {
            if analysis.isValid {
                VStack(alignment: .leading, spacing: 12) {
                    imageSurface
                    if loading { ProgressView(text("visionImage.loading")) }
                    if preview == nil && !loading {
                        Text(text("visionImage.coordinatesOnly"))
                            .font(.caption).hanlinSecondaryForeground()
                    }
                    if let previewError {
                        Text(previewError).font(.caption).hanlinSecondaryForeground().textSelection(.enabled)
                    }
                    if presentationMode == .expanded {
                        controls
                        sourceDetails
                        observationDetails
                    }
                }
            } else {
                Label(text("visionImage.invalidGeometry"), systemImage: "exclamationmark.triangle")
                    .hanlinSecondaryForeground()
            }
        }
        .task(id: sourceRequest) { await loadSource(sourceRequest) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshID = UUID() } }
        .onDisappear { preview = nil }
    }

    private var imageSurface: some View {
        GeometryReader { proxy in
            if let fit = NativeUIImageGeometry.fit(imageWidth: Double(analysis.source.pixelWidth),
                imageHeight: Double(analysis.source.pixelHeight), viewportWidth: proxy.size.width,
                viewportHeight: proxy.size.height) {
                let selected = selection
                let observations = visible.filter { selected == nil || $0.id == selected }
                let options = NativeUIImageOverlayOptions(selectedID: selected, showsBounds: showsBounds,
                    showsCorners: showsCorners, showsPoints: showsPoints, showsLandmarks: showsLandmarks,
                    showsLabels: showsLabels, differentiateWithoutColor: differentiateWithoutColor,
                    minimumConfidence: minimumConfidence)
                let hasPreview = preview != nil
                let opacity = overlayOpacity
                let region = showsRegion ? analysis.requestedRegion : nil
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(.secondary.opacity(0.08))
                        .frame(width: fit.width, height: fit.height).position(x: fit.x + fit.width / 2, y: fit.y + fit.height / 2)
                    if let preview {
                        Image(uiImage: preview).resizable()
                            .frame(width: fit.width, height: fit.height)
                            .position(x: fit.x + fit.width / 2, y: fit.y + fit.height / 2)
                    }
                    Canvas { context, _ in
                        let clip = CGRect(x: fit.x, y: fit.y, width: fit.width, height: fit.height)
                        context.clip(to: Path(clip))
                        if !hasPreview { Self.drawGrid(in: &context, fit: fit) }
                        context.opacity = opacity
                        if let region,
                           let rect = NativeUIImageGeometry.displayRect(region, in: fit) {
                            context.stroke(Path(CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)),
                                with: .color(.primary), style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                        }
                        for item in observations { Self.draw(item, in: &context, fit: fit, options: options) }
                    }
                    .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { event in
                    guard let point = NativeUIImageGeometry.normalizedPoint(.init(x: event.location.x, y: event.location.y), in: fit) else { return }
                    selectedID = visible.filter { $0.value.bounds?.contains(point) == true }.min {
                        let a = $0.value.bounds!, b = $1.value.bounds!
                        return a.width * a.height < b.width * b.height
                    }?.id
                })
            }
        }
        .frame(height: presentationMode == .compact ? 180 : 360)
        // Physical image axes never mirror in RTL. Controls and descriptions do.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text(preview == nil ? "visionImage.coordinateDiagram" : "visionImage.sourceWithOverlays"))
        .accessibilityValue(text("visionImage.observations") + ": " + drawn.count.formatted())
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(text("visionImage.selection"), selection: Binding(get: { selection }, set: { selectedID = $0 })) {
                Text(text("visionImage.allObservations")).tag(String?.none)
                ForEach(visible) { item in
                    Text(label(item)).tag(Optional(item.id))
                }
            }
            DisclosureGroup(text("visionImage.displayOptions")) {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(text("visionImage.bounds"), isOn: $showsBounds)
                    Toggle(text("visionImage.corners"), isOn: $showsCorners)
                    Toggle(text("visionImage.points"), isOn: $showsPoints)
                    Toggle(text("visionImage.landmarks"), isOn: $showsLandmarks)
                    Toggle(text("visionImage.labels"), isOn: $showsLabels)
                    Toggle(text("visionImage.requestedRegion"), isOn: $showsRegion)
                    LabeledContent(text("visionImage.minimumConfidence"), value: minimumConfidence.formatted(.percent.precision(.fractionLength(0))))
                    Slider(value: $minimumConfidence, in: 0...1).accessibilityLabel(text("visionImage.minimumConfidence"))
                    LabeledContent(text("visionImage.overlayOpacity"), value: overlayOpacity.formatted(.percent.precision(.fractionLength(0))))
                    Slider(value: $overlayOpacity, in: 0...1).accessibilityLabel(text("visionImage.overlayOpacity"))
                    if analysis.sourceFile != nil {
                        LabeledContent(text("visionImage.previewDimension")) {
                            TextField(text("visionImage.previewDimension"), value: $requestedPreviewDimension, format: .number)
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        }
                        Button(text("visionImage.reloadPreview")) {
                            previewDimension = requestedPreviewDimension; refreshID = UUID()
                        }.disabled(requestedPreviewDimension <= 0 || loading)
                        Text(text("visionImage.previewDimensionDetail")).font(.caption).hanlinSecondaryForeground()
                    }
                }.padding(.top, 6)
            }
        }
    }

    private var sourceDetails: some View {
        DisclosureGroup(text("visionImage.sourceDetails")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(text("visionImage.axes")).font(.callout)
                LabeledContent(text("visionImage.analysisSize"), value: pixelSize(analysis.source.pixelWidth, analysis.source.pixelHeight))
                LabeledContent(text("visionImage.originalSize"), value: pixelSize(analysis.source.originalPixelWidth, analysis.source.originalPixelHeight))
                LabeledContent(text("visionImage.orientation"),
                    value: text("visionImage.orientation" + String(analysis.source.orientation)) + " (" + String(analysis.source.orientation) + ")")
                LabeledContent(text("visionImage.downsampled"), value: text(analysis.source.wasDownsampled ? "visionImage.yes" : "visionImage.no"))
                LabeledContent(text("visionImage.operation"), value: analysis.operation)
                if let revision = analysis.requestRevision {
                    LabeledContent(text("visionImage.requestRevision"), value: revision.formatted())
                }
                if let file = analysis.sourceFile { LabeledContent(text("visionImage.sourceFile"), value: file.fileName) }
                LabeledContent(text("visionImage.requestedRegion")) {
                    if let region = analysis.requestedRegion {
                        Text(rectText(region)).font(.caption.monospaced())
                            .environment(\.layoutDirection, .leftToRight)
                    } else { Text(text("visionImage.wholeImage")) }
                }
                if let crop = analysis.cropAndScale {
                    LabeledContent(text("visionImage.cropAndScale"), value: HanlinVisionImageText.crop(crop))
                }
                if let cropped = analysis.cropToInstances {
                    LabeledContent(text("visionImage.outputCropped"), value: text(cropped ? "visionImage.yes" : "visionImage.no"))
                }
                Text(text("visionImage.cropDetail")).font(.caption).hanlinSecondaryForeground()
                if analysis.observations.contains(where: \.hasClippedGeometry) {
                    Text(text("visionImage.clippedGeometry")).font(.caption).hanlinSecondaryForeground()
                }
            }.font(.subheadline).textSelection(.enabled).padding(.top, 6)
        }
    }

    private var observationDetails: some View {
        let rows = visible
        let selected = selection
        return VStack(alignment: .leading, spacing: 8) {
            Text(text("visionImage.observations") + " · " + rows.count.formatted() + "/" + analysis.observations.count.formatted())
                .font(.headline)
            if analysis.observations.isEmpty { Text(text("visionImage.noObservations")).hanlinSecondaryForeground() }
            ForEach(rows) { item in
                DisclosureGroup {
                    NativeUIImageObservationDetails(observation: item.value)
                    Button(text("visionImage.selectObservation")) { selectedID = item.id }
                } label: { Text(label(item)).fontWeight(selected == item.id ? .semibold : .regular) }
            }
        }
    }

    private func label(_ item: NativeUIImageIndexedObservation) -> String {
        "\(item.ordinal). " + (item.value.label.flatMap { $0.isEmpty ? nil : $0 } ?? HanlinVisionImageText.kind(item.value.kind))
    }
    private func pixelSize(_ width: Int, _ height: Int) -> String { "\(width) × \(height) px" }
    private func rectText(_ value: NativeUIImageAnalysis.Rect) -> String {
        "x: \(value.x), y: \(value.y), w: \(value.width), h: \(value.height)"
    }

    private func loadSource(_ request: SourceRequest) async {
        preview = nil; previewError = nil
        guard analysis.isValid, let file = request.file else { loading = false; return }
        guard let fileAccess else { previewError = text("visionImage.sourceUnavailable"); loading = false; return }
        loading = true
        defer { if sourceRequest == request { loading = false } }
        do {
            let url = try await fileAccess.resolve(file)
            let decoded = try await NativeUIImagePreviewDecoder.read(url, source: request.source,
                maximumPixelDimension: request.maximumPixelDimension)
            try Task.checkCancellation()
            // Check the same original authority and actual retained bytes after decoding.
            let current = try await fileAccess.resolve(file)
            try Task.checkCancellation()
            guard current == url && sourceRequest == request else { return }
            preview = try decoded.image()
        } catch is CancellationError { }
        catch let failure as NativeUIImagePreviewDecoder.Failure {
            guard sourceRequest == request && !Task.isCancelled else { return }
            previewError = text(failure == .sourceMismatch ? "visionImage.sourceMismatch" : "visionImage.invalidImage")
        } catch {
            guard sourceRequest == request && !Task.isCancelled else { return }
            previewError = error.localizedDescription
        }
    }

    private nonisolated static func drawGrid(in context: inout GraphicsContext, fit: NativeUIImageAnalysis.Rect) {
        var grid = Path()
        for fraction in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let x = fit.x + fraction * fit.width, y = fit.y + fraction * fit.height
            grid.move(to: .init(x: x, y: fit.y)); grid.addLine(to: .init(x: x, y: fit.y + fit.height))
            grid.move(to: .init(x: fit.x, y: y)); grid.addLine(to: .init(x: fit.x + fit.width, y: y))
        }
        context.stroke(grid, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
    }

    private nonisolated static func draw(_ item: NativeUIImageIndexedObservation, in context: inout GraphicsContext,
                      fit: NativeUIImageAnalysis.Rect, options: NativeUIImageOverlayOptions) {
        let value = item.value
        let color = Color(hue: Double((item.ordinal - 1) % 12) / 12, saturation: 0.8, brightness: 0.9)
        let stroke = StrokeStyle(lineWidth: options.selectedID == item.id ? 3 : 2,
            dash: options.differentiateWithoutColor && options.selectedID != item.id ? [5, 3] : [])
        if options.showsBounds, let bounds = value.bounds, let rect = NativeUIImageGeometry.displayRect(bounds, in: fit) {
            context.stroke(Path(CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)), with: .color(color), style: stroke)
        }
        if options.showsCorners, let polygon = value.cornerPolygon {
            var path = Path()
            for (index, point) in polygon.enumerated() {
                guard let location = NativeUIImageGeometry.displayPoint(point, in: fit) else { continue }
                if index == 0 { path.move(to: .init(x: location.x, y: location.y)) }
                else { path.addLine(to: .init(x: location.x, y: location.y)) }
            }
            path.closeSubpath(); context.stroke(path, with: .color(color), style: stroke)
        }
        var points: [NativeUIImageAnalysis.Point] = []
        if options.showsPoints { points.append(contentsOf: value.points.values) }
        if options.showsLandmarks { points.append(contentsOf: value.landmarks.values.flatMap { $0 }) }
        if options.showsCorners { points.append(contentsOf: value.corners.values) }
        for point in points where (point.confidence ?? 1) >= options.minimumConfidence {
            guard let location = NativeUIImageGeometry.displayPoint(point, in: fit) else { continue }
            context.fill(Path(ellipseIn: .init(x: location.x - 2.5, y: location.y - 2.5, width: 5, height: 5)), with: .color(color))
        }
        if options.showsLabels || options.differentiateWithoutColor {
            let anchor = value.bounds.map { NativeUIImageAnalysis.Point(x: $0.x, y: $0.y) }
                ?? value.points.sorted { $0.key < $1.key }.first?.value
                ?? value.corners.sorted { $0.key < $1.key }.first?.value
                ?? value.landmarks.sorted { $0.key < $1.key }.first?.value.first
            if let anchor, let point = NativeUIImageGeometry.displayPoint(anchor, in: fit) {
                let position = CGPoint(x: max(fit.x + 10, min(fit.x + fit.width - 10, point.x + 8)),
                    y: max(fit.y + 10, min(fit.y + fit.height - 10, point.y + 8)))
                context.fill(Path(ellipseIn: .init(x: position.x - 10, y: position.y - 10, width: 20, height: 20)), with: .color(.black.opacity(0.8)))
                context.draw(Text(item.ordinal.formatted()).font(.caption.monospacedDigit()).foregroundStyle(.white), at: position)
            }
        }
    }
}

private struct NativeUIImageObservationDetails: View {
    let observation: NativeUIImageAnalysis.Observation
    private func text(_ key: String) -> String { HanlinVisionImageText.value(key) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent(text("visionImage.kind"), value: HanlinVisionImageText.kind(observation.kind))
            LabeledContent(text("visionImage.observationID"), value: observation.id)
            if let confidence = observation.confidence {
                LabeledContent(text("visionImage.confidence"), value: confidence.formatted(.percent.precision(.fractionLength(1))))
            }
            if let bounds = observation.bounds {
                Text("x: \(bounds.x), y: \(bounds.y), w: \(bounds.width), h: \(bounds.height)")
                    .font(.caption.monospaced()).environment(\.layoutDirection, .leftToRight)
            }
            if !observation.hasGeometry { Text(text("visionImage.noGeometry")).hanlinSecondaryForeground() }
            pointGroup("visionImage.corners", values: observation.corners)
            pointGroup("visionImage.points", values: observation.points)
            ForEach(observation.landmarks.keys.sorted(), id: \.self) { name in
                DisclosureGroup(name) {
                    ForEach(Array((observation.landmarks[name] ?? []).enumerated()), id: \.offset) { index, point in
                        pointRow(String(index + 1), point: point)
                    }
                }
            }
        }.font(.subheadline).textSelection(.enabled).padding(.vertical, 6)
    }
    @ViewBuilder
    private func pointGroup(_ title: String, values: [String: NativeUIImageAnalysis.Point]) -> some View {
        if !values.isEmpty {
            DisclosureGroup(text(title)) {
                ForEach(values.keys.sorted(), id: \.self) { name in
                    if let point = values[name] { pointRow(name, point: point) }
                }
            }
        }
    }
    private func pointRow(_ name: String, point: NativeUIImageAnalysis.Point) -> some View {
        LabeledContent(name) {
            VStack(alignment: .leading) {
                Text("x: \(point.x), y: \(point.y)").font(.caption.monospaced())
                if let confidence = point.confidence { Text(confidence.formatted(.percent.precision(.fractionLength(1)))).font(.caption) }
            }.environment(\.layoutDirection, .leftToRight)
        }
    }
}
