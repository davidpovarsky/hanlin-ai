import Foundation
#if canImport(CoreImage) && canImport(ImageIO) && canImport(CoreText) && canImport(Darwin)
import CoreImage
import CoreGraphics
import CoreText
import ImageIO

extension HanlinAppleImageService {
    static func apply(_ edit: HanlinAppleImageEdit, image: CIImage,
                      overlays: [HanlinAppleResourceInput], budget: Int?) throws -> CIImage {
        var inputAdmission = try HanlinAppleImageInputAdmission(budget: .standard)
        return try apply(edit, image: image, overlays: overlays, budget: budget, inputAdmission: &inputAdmission)
    }

    static func apply(_ edit: HanlinAppleImageEdit, image: CIImage,
                      overlays: [HanlinAppleResourceInput], budget: Int?,
                      inputAdmission: inout HanlinAppleImageInputAdmission) throws -> CIImage {
        switch edit.kind {
        case .crop:
            return normalized(image.cropped(to: try nativeRect(edit.rect!, image: image)))
        case .resize:
            let width = Double(edit.width!), height = Double(edit.height!)
            try validatePixels(width: width, height: height, budget: budget)
            return try resized(image, width: width, height: height, mode: edit.resizeMode ?? .fit)
        case .rotate:
            let radians = -edit.degrees!.truncatingRemainder(dividingBy: 360) * .pi / 180
            // Quarter turns use exact matrices, avoiding spurious extra pixels
            // from floating-point sine/cosine extents.
            let degrees = edit.degrees!.truncatingRemainder(dividingBy: 360)
            let transform: CGAffineTransform
            if degrees == 90 || degrees == -270 { transform = .init(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 0) }
            else if degrees == -90 || degrees == 270 { transform = .init(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0) }
            else if abs(degrees) == 180 { transform = .init(scaleX: -1, y: -1) }
            else { transform = .init(rotationAngle: radians) }
            return normalized(image.transformed(by: transform))
        case .flip:
            return normalized(image.transformed(by: .init(scaleX: edit.horizontal == true ? -1 : 1, y: edit.vertical == true ? -1 : 1)))
        case .blur:
            return try filtered("CIGaussianBlur", parameters: [kCIInputImageKey: image.clampedToExtent(), kCIInputRadiusKey: edit.radius!])
                .cropped(to: image.extent)
        case .sepia:
            return try filtered("CISepiaTone", parameters: [kCIInputImageKey: image, kCIInputIntensityKey: edit.intensity!])
        case .colorControls:
            return try filtered("CIColorControls", parameters: [kCIInputImageKey: image,
                kCIInputSaturationKey: edit.saturation ?? 1, kCIInputBrightnessKey: edit.brightness ?? 0,
                kCIInputContrastKey: edit.contrast ?? 1])
        case .perspective:
            let points = edit.points!
            guard points.allSatisfy({ $0.x <= image.extent.width && $0.y <= image.extent.height }) else {
                throw HanlinImageOperationRequest.invalid("perspective_point_outside_current_image")
            }
            let crosses = (0..<4).map { index -> Double in
                let a = points[index], b = points[(index + 1) % 4], c = points[(index + 2) % 4]
                return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            }
            guard crosses.allSatisfy({ $0 > 0 }) else {
                throw HanlinImageOperationRequest.invalid("perspective_requires_convex_top_left_top_right_bottom_right_bottom_left")
            }
            let vectors = points.map { CIVector(x: $0.x, y: image.extent.height - $0.y) }
            return normalized(try filtered("CIPerspectiveCorrection", parameters: [kCIInputImageKey: image,
                "inputTopLeft": vectors[0], "inputTopRight": vectors[1], "inputBottomRight": vectors[2], "inputBottomLeft": vectors[3]]))
        case .composite:
            let rect = try nativeRect(edit.rect!, image: image)
            let input: HanlinAppleResourceInput
            if let index = edit.overlayInputIndex { input = overlays[index] }
            else { input = .data(try inputAdmission.inlineData(edit.overlayImageBase64!, invalidReason: "invalid_overlay_base64")) }
            let snapshot = try admittedSnapshot(input, admission: &inputAdmission)
            defer { snapshot.cleanup() }
            let source = try imageSource(snapshot.input)
            guard CGImageSourceGetCount(source) == 1 else { throw HanlinImageOperationRequest.invalid("overlay_must_be_single_frame") }
            let metadata = try properties(source, index: 0)
            let info = try imageInfo(source, index: 0, properties: metadata)
            try validatePixels(width: Double(info.pixelWidth), height: Double(info.pixelHeight), budget: budget)
            // Finish native decoding while the coordinated snapshot is alive.
            // The deferred Core Image graph must retain pixels, not a deleted file.
            guard let cg = CGImageSourceCreateImageAtIndex(source, 0,
                    [kCGImageSourceShouldCache: true, kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
                  let orientation = CGImagePropertyOrientation(rawValue: UInt32(info.orientation)) else {
                throw HanlinImageOperationRequest.invalid("overlay_decode_failed")
            }
            var layer = try resized(normalized(CIImage(cgImage: cg).oriented(orientation)), width: rect.width, height: rect.height, mode: .stretch)
            if let opacity = edit.opacity {
                layer = try filtered("CIColorMatrix", parameters: [kCIInputImageKey: layer,
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)])
            }
            return layer.transformed(by: .init(translationX: rect.minX, y: rect.minY)).composited(over: image).cropped(to: image.extent)
        case .text, .drawRectangle, .drawLine:
            return try drawing(edit, over: image)
        }
    }

    static func resized(_ image: CIImage, width: Double, height: Double, mode: HanlinImageResizeMode) throws -> CIImage {
        var x = width / image.extent.width, y = height / image.extent.height
        if mode == .fit { x = min(x, y); y = x }
        if mode == .fill { x = max(x, y); y = x }
        let scaled = normalized(try filtered("CILanczosScaleTransform", parameters:
            [kCIInputImageKey: image, kCIInputScaleKey: y, kCIInputAspectRatioKey: x / y]))
        if mode == .fill {
            return normalized(scaled.cropped(to: CGRect(x: (scaled.extent.width - width) / 2,
                y: (scaled.extent.height - height) / 2, width: width, height: height)))
        }
        let outputWidth = mode == .stretch ? width : max(1, (image.extent.width * x).rounded())
        let outputHeight = mode == .stretch ? height : max(1, (image.extent.height * y).rounded())
        return scaled.cropped(to: CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight))
    }

    static func drawing(_ edit: HanlinAppleImageEdit, over image: CIImage) throws -> CIImage {
        let width = Int(image.extent.integral.width), height = Int(image.extent.integral.height)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw HanlinImageOperationRequest.invalid("drawing_context_unavailable")
        }
        let color = edit.color ?? .init(red: 0, green: 0, blue: 0)
        let nativeColor = CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        context.setFillColor(nativeColor)
        context.setStrokeColor(nativeColor)
        context.setLineWidth(edit.lineWidth ?? 1)
        switch edit.kind {
        case .text:
            let rect = try nativeRect(edit.rect!, image: image)
            let name = edit.fontName ?? "Helvetica"
            let fonts = CTFontManagerCopyAvailablePostScriptNames() as? [String] ?? []
            guard fonts.contains(name) else { throw HanlinImageOperationRequest.invalid("unavailable_postscript_font:" + name) }
            let font = CTFontCreateWithName(name as CFString, edit.fontSize ?? 24, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                .init(kCTFontAttributeName as String): font,
                .init(kCTForegroundColorAttributeName as String): nativeColor]
            let text = NSAttributedString(string: edit.text!, attributes: attributes)
            let setter = CTFramesetterCreateWithAttributedString(text)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: text.length), CGPath(rect: rect, transform: nil), nil)
            guard CTFrameGetVisibleStringRange(frame).length == text.length else {
                throw HanlinImageOperationRequest.invalid("text_does_not_fit_requested_rectangle")
            }
            CTFrameDraw(frame, context)
        case .drawRectangle:
            let rect = try nativeRect(edit.rect!, image: image)
            if edit.fill == true { context.fill(rect) } else { context.stroke(rect) }
        case .drawLine:
            let points = edit.points!
            guard points.allSatisfy({ $0.x <= image.extent.width && $0.y <= image.extent.height }) else {
                throw HanlinImageOperationRequest.invalid("line_point_outside_current_image")
            }
            context.move(to: .init(x: points[0].x, y: image.extent.height - points[0].y))
            context.addLine(to: .init(x: points[1].x, y: image.extent.height - points[1].y))
            context.strokePath()
        default: preconditionFailure("Only drawing edits use the Core Graphics path")
        }
        guard let layer = context.makeImage() else { throw HanlinImageOperationRequest.invalid("drawing_failed") }
        return CIImage(cgImage: layer).composited(over: image).cropped(to: image.extent)
    }
}
#endif
