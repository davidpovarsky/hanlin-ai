import Foundation
import HanlinScriptDeviceServices

/// Maps completed native observations into the existing provider-neutral card.
/// No Vision execution, coordinate inference, file authority or image processing.
enum HanlinVisionPresentation {
    static func analysis(result: HanlinVisionOperationResult, request: HanlinVisionOperationRequest? = nil,
                         sourceFile: NativeUIFileReference? = nil) -> NativeUIImageAnalysis? {
        guard let image = result.image else { return nil }
        return .init(source: .init(pixelWidth: image.pixelWidth, pixelHeight: image.pixelHeight,
            originalPixelWidth: image.originalPixelWidth, originalPixelHeight: image.originalPixelHeight,
            orientation: image.orientation, wasDownsampled: image.wasDownsampled),
            sourceFile: sourceFile, operation: result.operation.rawValue, requestRevision: result.requestRevision,
            requestedRegion: (request?.region).map(rect), cropAndScale: request?.cropAndScale?.rawValue,
            cropToInstances: request?.cropToInstances,
            observations: result.observations.map { value in
                .init(id: value.id.uuidString, kind: value.kind,
                    label: value.text ?? value.identifier ?? value.symbology,
                    confidence: value.confidence, bounds: value.bounds.map(rect),
                    corners: value.corners?.mapValues(point) ?? [:],
                    points: value.points?.mapValues(point) ?? [:],
                    landmarks: value.landmarks?.mapValues { $0.map(point) } ?? [:])
            })
    }

    private static func point(_ value: HanlinAppleVisionPoint) -> NativeUIImageAnalysis.Point {
        .init(x: value.x, y: value.y, confidence: value.confidence)
    }
    private static func rect(_ value: HanlinAppleVisionRect) -> NativeUIImageAnalysis.Rect {
        .init(x: value.x, y: value.y, width: value.width, height: value.height)
    }
}
