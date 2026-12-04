import Foundation
import HanlinPlatformContracts
#if canImport(CoreImage) && canImport(ImageIO) && canImport(CoreText) && canImport(Darwin)
import CoreImage
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

/// One call owns its ImageIO source, Core Image graph, renderer and staged
/// output. Callers resolve grants/artifacts before supplying resource inputs.
public struct HanlinAppleImageService: Sendable {
    public init() {}

    public func execute(_ request: HanlinImageOperationRequest,
                        input: HanlinAppleResourceInput? = nil,
                        overlayInputs: [HanlinAppleResourceInput] = [],
                        outputURL: URL? = nil) async throws -> HanlinImageOperationResult {
        try await execute(request, input: input, overlayInputs: overlayInputs,
            outputURL: outputURL, inputBudget: .standard)
    }

    public func execute(_ request: HanlinImageOperationRequest,
                        input: HanlinAppleResourceInput? = nil,
                        overlayInputs: [HanlinAppleResourceInput] = [],
                        outputURL: URL? = nil,
                        inputBudget: HanlinAppleImageInputBudget) async throws -> HanlinImageOperationResult {
        try Task.checkCancellation()
        try request.validate(externalImageProvided: input != nil,
            externalOverlayCount: overlayInputs.count, inputBudget: inputBudget)
        if outputURL != nil, request.operation != .render && request.operation != .generateQR {
            throw HanlinImageOperationRequest.invalid("output_not_applicable")
        }
        let worker = Task.detached(priority: .userInitiated) {
            try autoreleasepool {
                try Self.perform(request, input: input, overlays: overlayInputs,
                    outputURL: outputURL, inputBudget: inputBudget)
            }
        }
        // Core Image/ImageIO do not expose an interrupt for these synchronous
        // operations. Cancellation is checked between stages and before commit;
        // the worker is always joined, so snapshots cannot outlive the call.
        return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    }

    static let filterNames = ["CILanczosScaleTransform", "CIColorControls", "CIGaussianBlur", "CISepiaTone",
                              "CIPerspectiveCorrection", "CIColorMatrix", "CIQRCodeGenerator"]

    private static func perform(_ request: HanlinImageOperationRequest, input: HanlinAppleResourceInput?,
                                overlays: [HanlinAppleResourceInput], outputURL: URL?,
                                inputBudget: HanlinAppleImageInputBudget) throws -> HanlinImageOperationResult {
        try Task.checkCancellation()
        var inputAdmission = try HanlinAppleImageInputAdmission(budget: inputBudget)
        var result = HanlinImageOperationResult(operation: request.operation)
        if request.operation == .capabilities {
            result.capabilities = .init(readableTypeIdentifiers: (CGImageSourceCopyTypeIdentifiers() as? [String] ?? []).sorted(),
                writableTypeIdentifiers: (CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []).sorted(),
                edits: HanlinImageEditKind.allCases,
                nativeFilters: filterNames.filter { CIFilter(name: $0) != nil },
                availablePostScriptFonts: (CTFontManagerCopyAvailablePostScriptNames() as? [String] ?? []).sorted(),
                coordinateSystem: "pixels; top-left; orientation corrected; relative to the image after preceding edits")
            try Task.checkCancellation()
            return result
        }

        var sourceProperties: [String: Any] = [:]
        var originalColorSpace: CGColorSpace?
        var image: CIImage
        if request.operation == .generateQR {
            image = try qrImage(request)
        } else {
            let resource: HanlinAppleResourceInput
            if let input { resource = input }
            else {
                resource = .data(try inputAdmission.inlineData(request.imageBase64!, invalidReason: "invalid_image_base64"))
            }
            let snapshot = try admittedSnapshot(resource, admission: &inputAdmission)
            defer { snapshot.cleanup() }
            let source = try imageSource(snapshot.input)
            let index = request.imageIndex ?? 0
            sourceProperties = try properties(source, index: index)
            result.input = try imageInfo(source, index: index, properties: sourceProperties)
            if request.operation == .metadata { try Task.checkCancellation(); return result }
            guard CGImageSourceGetCount(source) == 1 || request.imageIndex != nil else {
                throw HanlinImageOperationRequest.invalid("explicit_frame_index_required_for_multiframe_render")
            }
            try validatePixels(width: Double(result.input!.pixelWidth), height: Double(result.input!.pixelHeight), budget: request.maximumPixelCount)
            guard let decoded = CGImageSourceCreateImageAtIndex(source, index,
                    [kCGImageSourceShouldCache: true, kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {
                throw HanlinImageOperationRequest.invalid("image_decode_failed")
            }
            originalColorSpace = decoded.colorSpace
            let orientation = request.orientation ?? result.input!.orientation
            guard let nativeOrientation = CGImagePropertyOrientation(rawValue: UInt32(orientation)) else {
                throw HanlinImageOperationRequest.invalid("unsupported_orientation_metadata")
            }
            // CGImage retains its pixels after the coordinated snapshot closes.
            image = normalized(CIImage(cgImage: decoded).oriented(nativeOrientation))
        }

        for edit in request.edits ?? [] {
            try Task.checkCancellation()
            image = try apply(edit, image: image, overlays: overlays, budget: request.maximumPixelCount,
                inputAdmission: &inputAdmission)
            try validateExtent(image.extent, budget: request.maximumPixelCount)
        }
        image = normalized(image)
        try validateExtent(image.extent, budget: request.maximumPixelCount)
        let encoding = request.encoding ?? .init()
        let typeIdentifier = encoding.typeIdentifier ?? UTType.png.identifier
        guard (CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []).contains(typeIdentifier) else {
            throw HanlinImageOperationRequest.invalid("unsupported_native_output_type:" + typeIdentifier)
        }
        if encoding.compressionQuality != nil,
           ![UTType.jpeg.identifier, UTType.heic.identifier].contains(typeIdentifier) {
            throw HanlinImageOperationRequest.invalid("compression_quality_requires_jpeg_or_heic")
        }
        if UTType(typeIdentifier)?.conforms(to: .jpeg) == true, encoding.backgroundColor == nil {
            throw HanlinImageOperationRequest.invalid("jpeg_requires_explicit_opaque_background")
        }
        if let background = encoding.backgroundColor {
            image = image.composited(over: CIImage(color: ciColor(background)).cropped(to: image.extent))
        }
        let colorSpace: CGColorSpace
        switch encoding.colorSpace ?? .source {
        case .sRGB: colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        case .displayP3: colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
        case .source:
            if let originalColorSpace, originalColorSpace.model == .rgb { colorSpace = originalColorSpace }
            else {
                colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
                if originalColorSpace != nil { result.warnings.append("Source color model is not RGB; pixels are converted to sRGB for this RGBA renderer.") }
            }
        }
        #if targetEnvironment(simulator)
        let context = CIContext(options: [.useSoftwareRenderer: true])
        #else
        let context = CIContext()
        #endif
        try Task.checkCancellation()
        guard let rendered = context.createCGImage(image, from: image.extent.integral, format: .RGBA8, colorSpace: colorSpace) else {
            throw HanlinImageOperationRequest.invalid("native_render_failed")
        }
        try Task.checkCancellation()
        let output = try HanlinAppleResourceOutput(newFileURL: outputURL)
        defer { output.cleanup() }
        let staged = output.fileURL(extension: UTType(typeIdentifier)?.preferredFilenameExtension)
        guard let destination = CGImageDestinationCreateWithURL(staged as CFURL, typeIdentifier as CFString, 1, nil) else {
            throw HanlinImageOperationRequest.invalid("native_encoder_unavailable")
        }
        var metadata = outputProperties(sourceProperties, changes: request.metadata, width: rendered.width, height: rendered.height)
        if let quality = encoding.compressionQuality { metadata[kCGImageDestinationLossyCompressionQuality as String] = quality }
        CGImageDestinationAddImage(destination, rendered, metadata as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw HanlinImageOperationRequest.invalid("native_encoding_failed") }
        try Task.checkCancellation()
        let encodedSource = try imageSource(.fileURL(staged))
        result.outputMetadata = try imageInfo(encodedSource, index: 0, properties: properties(encodedSource, index: 0))
        let size = try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!
        var artifact = HanlinAppleImageArtifact(typeIdentifier: typeIdentifier, mimeType: UTType(typeIdentifier)?.preferredMIMEType,
            pixelWidth: rendered.width, pixelHeight: rendered.height, byteCount: size,
            colorSpaceName: colorSpace.name.map { $0 as String })
        if let outputURL {
            try output.commit(staged, checkCancellation: Task.checkCancellation)
            artifact.fileURL = outputURL.absoluteString
            // Acknowledgment of the successful exclusive rename is authoritative.
        } else {
            artifact.dataBase64 = try Data(contentsOf: staged).base64EncodedString()
            try Task.checkCancellation()
        }
        result.output = artifact
        return result
    }

    static func imageSource(_ input: HanlinAppleResourceInput) throws -> CGImageSource {
        let source: CGImageSource?
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        switch input {
        case .data(let data): source = CGImageSourceCreateWithData(data as CFData, options)
        case .fileURL(let url): source = CGImageSourceCreateWithURL(url as CFURL, options)
        }
        guard let source, CGImageSourceGetCount(source) > 0 else { throw HanlinImageOperationRequest.invalid("invalid_or_unsupported_image") }
        return source
    }

    /// The existing resource coordinator owns every snapshot and its bounded
    /// copy. Only the actual call-owned input size is charged, once per read.
    static func admittedSnapshot(_ input: HanlinAppleResourceInput,
                                 admission: inout HanlinAppleImageInputAdmission) throws -> HanlinAppleResourceSnapshot {
        try Task.checkCancellation()
        let maximum = try admission.maximumNextReadByteCount()
        let snapshot = try HanlinAppleResourceAccess.snapshot(input, maximumByteCount: maximum,
            checkCancellation: Task.checkCancellation)
        do {
            try Task.checkCancellation()
            let count: Int
            switch snapshot.input {
            case .data(let data): count = data.count
            case .fileURL(let url):
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size >= 0 else {
                    throw HanlinImageOperationRequest.invalid("snapshot_size_unavailable")
                }
                count = size
            }
            try admission.recordByteCount(count)
            return snapshot
        } catch {
            snapshot.cleanup()
            throw error
        }
    }

    static func normalized(_ image: CIImage) -> CIImage {
        image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
    }
    static func ciColor(_ color: HanlinAppleImageColor) -> CIColor {
        CIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
    }
    static func validateExtent(_ extent: CGRect, budget: Int?) throws {
        guard !extent.isInfinite, !extent.isNull, extent.origin.x.isFinite, extent.origin.y.isFinite else {
            throw HanlinImageOperationRequest.invalid("finite_output_extent_required")
        }
        try validatePixels(width: extent.integral.width, height: extent.integral.height, budget: budget)
    }
    static func validatePixels(width: Double, height: Double, budget: Int?) throws {
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              width < Double(Int.max), height < Double(Int.max), width * height < Double(Int.max / 4) else {
            throw HanlinImageOperationRequest.invalid("invalid_or_overflowing_pixel_count")
        }
        if let budget, width * height > Double(budget) { throw HanlinImageOperationRequest.invalid("requested_pixel_budget_exceeded") }
    }
    static func nativeRect(_ rect: HanlinAppleImageRect, image: CIImage) throws -> CGRect {
        guard rect.x + rect.width <= image.extent.width, rect.y + rect.height <= image.extent.height else {
            throw HanlinImageOperationRequest.invalid("rectangle_outside_current_oriented_image")
        }
        return CGRect(x: rect.x, y: image.extent.height - rect.y - rect.height, width: rect.width, height: rect.height)
    }
    static func filtered(_ name: String, parameters: [String: Any]) throws -> CIImage {
        guard let filter = CIFilter(name: name, parameters: parameters), let output = filter.outputImage else {
            throw HanlinImageOperationRequest.invalid("native_filter_failed:" + name)
        }
        return output
    }
    static func qrImage(_ request: HanlinImageOperationRequest) throws -> CIImage {
        let qr = try filtered("CIQRCodeGenerator", parameters: ["inputMessage": Data(request.message!.utf8),
            "inputCorrectionLevel": (request.correctionLevel ?? .M).rawValue])
        let margin = Double(request.quietZoneModules ?? 4)
        let scale = Double(request.moduleScale ?? 8)
        let width = qr.extent.width + margin * 2, height = qr.extent.height + margin * 2
        try validatePixels(width: width * scale, height: height * scale, budget: request.maximumPixelCount)
        let white = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
        return normalized(qr).transformed(by: .init(translationX: margin, y: margin))
            .composited(over: white).transformed(by: .init(scaleX: scale, y: scale))
    }
}
#endif
