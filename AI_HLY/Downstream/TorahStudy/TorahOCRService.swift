import Foundation
import HanlinScriptDeviceServices
import TorahLibraryKit
#if canImport(UIKit)
import UIKit
#endif
#if canImport(ImageIO)
import ImageIO
#endif

#if canImport(UIKit) && canImport(ImageIO)
extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
#endif

public enum TorahOCRService {
    /// Performs local OCR on an image data using Apple Vision framework.
    public static func performLocalOCR(
        imageData: Data,
        region: (x: Double, y: Double, width: Double, height: Double)? = nil
    ) async throws -> (rawText: String, lines: [(text: String, box: (x: Double, y: Double, width: Double, height: Double), confidence: Double)], recognitionLanguages: [String]) {
        #if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
        let vision = HanlinAppleVisionService()
        var discovery = HanlinVisionOperationRequest(operation: .supportedLanguages)
        discovery.recognitionLevel = .accurate
        let supported = try await vision.execute(discovery).supportedLanguages ?? []
        let preferred = ["he", "en"].compactMap { language in
            supported.first { Locale(identifier: $0).language.languageCode?.identifier == language }
        }

        var request = HanlinVisionOperationRequest(operation: .recognizeText)
        request.recognitionLevel = .accurate
        if !preferred.isEmpty { request.recognitionLanguages = preferred }
        request.usesLanguageCorrection = false // Preserve rabbinic abbreviations.
        if let r = region {
            // Preserve the existing caller's top-left clipping convention.
            let x = max(0.0, min(1.0, r.x))
            let y = max(0.0, min(1.0, r.y))
            let width = max(0.0, min(1.0 - x, r.width))
            let height = max(0.0, min(1.0 - y, r.height))
            request.region = .init(x: x, y: y, width: width, height: height)
        }
        let result = try await vision.execute(request, input: .data(imageData))
        let lines = result.observations.compactMap { observation -> (text: String, box: (x: Double, y: Double, width: Double, height: Double), confidence: Double)? in
            guard let text = observation.text, let box = observation.bounds else { return nil }
            return (text, (box.x, box.y, box.width, box.height), observation.confidence)
        }
        return (result.text ?? "", lines, result.effectiveLanguages ?? [])
        #else
        throw ITorahSharedStorageError.directoryNotFound("Apple Vision framework is unavailable in this environment")
        #endif
    }
}
