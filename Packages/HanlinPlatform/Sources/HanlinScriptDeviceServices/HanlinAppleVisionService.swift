import Foundation
#if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
@preconcurrency import Vision
import ImageIO
import CoreImage
import CoreGraphics
import CoreVideo
import CoreML

/// Native Vision requests run off the main actor. Every call owns its request
/// and cancellation state; consumers do not share mutable Vision observations.
public struct HanlinAppleVisionService: Sendable {
    private static let queue = DispatchQueue(label: "Hanlin.Apple.Vision", qos: .userInitiated, attributes: .concurrent)

    public init() {}

    public func execute(_ request: HanlinVisionOperationRequest, input: HanlinAppleVisionInput? = nil,
                        comparisonInput: HanlinAppleVisionInput? = nil) async throws -> HanlinVisionOperationResult {
        try await execute(request, input: input, comparisonInput: comparisonInput, inputBudget: .standard)
    }

    public func execute(_ request: HanlinVisionOperationRequest, input: HanlinAppleVisionInput? = nil,
                        comparisonInput: HanlinAppleVisionInput? = nil,
                        inputBudget: HanlinAppleVisionInputBudget) async throws -> HanlinVisionOperationResult {
        try Task.checkCancellation()
        try request.validate(externalImageProvided: input != nil, externalComparisonProvided: comparisonInput != nil,
                             inputBudget: inputBudget)
        if request.operation == .recognizeDocument || request.operation == .documentCapabilities {
            return try await executeDocument(request, input: input, inputBudget: inputBudget)
        }
        let cancellation = HanlinAppleVisionCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                Self.queue.async {
                    do {
                        let result = try autoreleasepool {
                            try cancellation.check()
                            return try Self.perform(request, input: input, comparisonInput: comparisonInput,
                                                    inputBudget: inputBudget, cancellation: cancellation)
                        }
                        try cancellation.check()
                        continuation.resume(returning: result)
                    } catch { continuation.resume(throwing: cancellation.failure(error)) }
                }
            }
        } onCancel: { cancellation.cancel() }
    }

    private static func perform(_ options: HanlinVisionOperationRequest, input: HanlinAppleVisionInput?,
                                comparisonInput: HanlinAppleVisionInput?, inputBudget: HanlinAppleVisionInputBudget,
                                cancellation: HanlinAppleVisionCancellation) throws -> HanlinVisionOperationResult {
        var result = HanlinVisionOperationResult(operation: options.operation)
        if options.operation == .supportedLanguages {
            let request = VNRecognizeTextRequest()
            try configure(request, options: options)
            request.recognitionLevel = options.recognitionLevel == .fast ? .fast : .accurate
            result.requestRevision = request.revision
            result.supportedLanguages = try request.supportedRecognitionLanguages()
            return result
        }
        if options.operation == .supportedSymbologies {
            let request = VNDetectBarcodesRequest()
            try configure(request, options: options)
            result.requestRevision = request.revision
            result.supportedSymbologies = try request.supportedSymbologies().map(\.rawValue)
            return result
        }
        var admission = try HanlinAppleVisionInputAdmission(budget: inputBudget)
        let prepared = try prepare(input: input, base64: options.imageBase64, orientation: options.orientation,
                                   maximumDimension: options.maximumImageDimension, admission: &admission,
                                   cancellation: cancellation)
        result.image = prepared.info
        defer { prepared.resource.cleanup() }
        let handler = prepared.handler
        func run(_ request: VNImageBasedRequest) throws {
            try configure(request, options: options)
            result.requestRevision = request.revision
            result.warnings.append(contentsOf: try configureSimulatorComputeDevices(request))
            try cancellation.bind(request)
            try handler.perform([request])
            try cancellation.check()
        }
        switch options.operation {
        case .recognizeText:
            let request = VNRecognizeTextRequest()
            try configure(request, options: options)
            request.recognitionLevel = options.recognitionLevel == .fast ? .fast : .accurate
            let supported = try request.supportedRecognitionLanguages()
            if let languages = options.recognitionLanguages {
                request.recognitionLanguages = try resolveLanguages(languages, supported: supported)
            }
            if let value = options.automaticallyDetectsLanguage { request.automaticallyDetectsLanguage = value }
            if let value = options.usesLanguageCorrection { request.usesLanguageCorrection = value }
            if let value = options.customWords { request.customWords = value }
            if let value = options.minimumTextHeight { request.minimumTextHeight = Float(value) }
            try run(request)
            result.effectiveLanguages = request.recognitionLanguages
            result.observations = (request.results ?? []).compactMap { value in
                let candidates = value.topCandidates(options.topCandidates ?? 1)
                guard let first = candidates.first else { return nil }
                var row = rectangle(value, kind: "text", confidence: Double(first.confidence))
                row.text = candidates.first?.string
                row.textCandidates = candidates.map { .init(text: $0.string, confidence: Double($0.confidence)) }
                return row
            }
        case .barcodes:
            let detected = try detectBarcodes(options: options, handler: handler, cancellation: cancellation)
            result.requestRevision = detected.revision
            result.warnings.append(contentsOf: detected.warnings)
            result.observations = detected.observations.map { value in
                var row = rectangle(value, kind: "barcode", within: options.region)
                row.symbology = value.symbology.rawValue; row.text = value.payloadStringValue
                row.payloadBase64 = value.payloadData?.base64EncodedString()
                row.supplementalText = value.supplementalPayloadString
                row.supplementalPayloadBase64 = value.supplementalPayloadData?.base64EncodedString()
                row.isGS1DataCarrier = value.isGS1DataCarrier; row.isColorInverted = value.isColorInverted
                return row
            }
        case .rectangles:
            let request = VNDetectRectanglesRequest()
            if let value = options.minimumAspectRatio { request.minimumAspectRatio = Float(value) }
            if let value = options.maximumAspectRatio { request.maximumAspectRatio = Float(value) }
            if let value = options.minimumSize { request.minimumSize = Float(value) }
            if let value = options.quadratureTolerance { request.quadratureTolerance = Float(value) }
            request.minimumConfidence = Float(options.minimumConfidence ?? 0)
            // Zero is the public native API's unbounded observation setting.
            request.maximumObservations = options.maximumObservations ?? 0
            try run(request)
            result.observations = (request.results ?? []).map { rectangle($0, kind: "rectangle") }
        case .classifyImage:
            let request = VNClassifyImageRequest()
            try run(request)
            result.observations = (request.results ?? []).map {
                var row = HanlinAppleVisionObservation(id: $0.uuid, kind: "classification", confidence: Double($0.confidence))
                row.identifier = $0.identifier; return row
            }
        case .faces, .faceLandmarks:
            let faces: [VNFaceObservation]
            if options.operation == .faceLandmarks {
                let request = VNDetectFaceLandmarksRequest()
                try run(request); faces = request.results ?? []
            } else {
                let request = VNDetectFaceRectanglesRequest()
                try run(request); faces = request.results ?? []
            }
            result.observations = faces.map { value in
                var row = HanlinAppleVisionObservation(id: value.uuid, kind: "face", confidence: Double(value.confidence))
                row.bounds = rect(value.boundingBox)
                row.rollRadians = value.roll?.doubleValue; row.yawRadians = value.yaw?.doubleValue
                row.pitchRadians = value.pitch?.doubleValue
                if let landmarks = value.landmarks { row.landmarks = landmarkValues(landmarks, face: value.boundingBox) }
                return row
            }
        case .humanRectangles:
            let request = VNDetectHumanRectanglesRequest()
            if let value = options.upperBodyOnly { request.upperBodyOnly = value }
            try run(request)
            result.observations = (request.results ?? []).map {
                var row = HanlinAppleVisionObservation(id: $0.uuid, kind: "human", confidence: Double($0.confidence))
                row.bounds = rect($0.boundingBox); row.upperBodyOnly = $0.upperBodyOnly; return row
            }
        case .bodyPose:
            let request = VNDetectHumanBodyPoseRequest()
            try run(request)
            result.observations = try (request.results ?? []).map { value in
                var row = HanlinAppleVisionObservation(id: value.uuid, kind: "bodyPose", confidence: Double(value.confidence))
                row.points = pointValues(try value.recognizedPoints(.all).values)
                return row
            }
        case .handPose:
            let request = VNDetectHumanHandPoseRequest()
            try configure(request, options: options)
            if let count = options.maximumHandCount {
                // SDK27 documents a real maximum of six for revision1.
                guard request.revision != 1 || count <= 6 else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vision_revision1_native_hand_limit_6")
                }
                request.maximumHandCount = count
            }
            try run(request)
            result.observations = try (request.results ?? []).map { value in
                var row = HanlinAppleVisionObservation(id: value.uuid, kind: "handPose", confidence: Double(value.confidence))
                row.points = pointValues(try value.recognizedPoints(.all).values)
                switch value.chirality {
                case .left: row.chirality = "left"
                case .right: row.chirality = "right"
                case .unknown: row.chirality = "unknown"
                @unknown default: row.chirality = "unknown"
                }
                return row
            }
        case .attentionSaliency, .objectSaliency:
            let observations: [VNSaliencyImageObservation]
            if options.operation == .attentionSaliency {
                let request = VNGenerateAttentionBasedSaliencyImageRequest()
                try run(request); observations = request.results ?? []
            } else {
                let request = VNGenerateObjectnessBasedSaliencyImageRequest()
                try run(request); observations = request.results ?? []
            }
            for observation in observations {
                result.observations += (observation.salientObjects ?? []).map { rectangle($0, kind: "salientObject") }
                if options.includeOutputImage == true {
                    result.outputImages.append(try imageResult(observation.pixelBuffer, kind: "saliency"))
                }
            }
        case .foregroundMask, .removeBackground:
            let request = VNGenerateForegroundInstanceMaskRequest()
            try run(request)
            guard let observation = request.results?.first else {
                result.instanceIDs = []; return result
            }
            let available = observation.allInstances
            let selected = options.instanceIDs.flatMap { $0.isEmpty ? nil : IndexSet($0) } ?? available
            guard selected.isSubset(of: available) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_foreground_instance_not_present")
            }
            result.instanceIDs = Array(available)
            guard !selected.isEmpty else { return result }
            let buffer: CVPixelBuffer
            if options.operation == .removeBackground {
                buffer = try observation.generateMaskedImage(ofInstances: selected, from: handler,
                    croppedToInstancesExtent: options.cropToInstances ?? false)
            } else {
                buffer = try observation.generateScaledMaskForImage(forInstances: selected, from: handler)
            }
            try cancellation.check()
            result.outputImages = [try imageResult(buffer, kind: options.operation == .removeBackground ? "foreground" : "mask")]
        case .personSegmentation:
            let request = VNGeneratePersonSegmentationRequest()
            switch options.quality ?? .accurate {
            case .accurate: request.qualityLevel = .accurate
            case .balanced: request.qualityLevel = .balanced
            case .fast: request.qualityLevel = .fast
            }
            request.outputPixelFormat = kCVPixelFormatType_OneComponent8
            try run(request)
            result.outputImages = try (request.results ?? []).map { try imageResult($0.pixelBuffer, kind: "personMask") }
        case .featurePrint, .compareImages:
            let request = VNGenerateImageFeaturePrintRequest()
            request.imageCropAndScaleOption = cropOption(options.cropAndScale)
            try run(request)
            guard let first = request.results?.first else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_feature_print_unavailable")
            }
            if options.operation == .featurePrint {
                let type: String
                switch first.elementType {
                case .float: type = "float32"
                case .double: type = "float64"
                case .unknown: type = "unknown"
                @unknown default: type = "unknown"
                }
                result.featurePrint = .init(revision: request.revision, elementType: type,
                    elementCount: first.elementCount, dataBase64: first.data.base64EncodedString())
            } else {
                let other = try prepare(input: comparisonInput, base64: options.comparisonImageBase64,
                    orientation: options.comparisonOrientation, maximumDimension: options.maximumImageDimension,
                    admission: &admission, cancellation: cancellation)
                defer { other.resource.cleanup() }
                let comparison = VNGenerateImageFeaturePrintRequest()
                try configure(comparison, options: options)
                comparison.revision = request.revision
                comparison.imageCropAndScaleOption = request.imageCropAndScaleOption
                result.warnings.append(contentsOf: try configureSimulatorComputeDevices(comparison))
                try cancellation.bind(comparison)
                try other.handler.perform([comparison])
                try cancellation.check()
                guard let second = comparison.results?.first else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vision_comparison_feature_print_unavailable")
                }
                var distance: Float = 0
                try first.computeDistance(&distance, to: second)
                result.distance = Double(distance)
            }
        case .supportedLanguages, .supportedSymbologies, .recognizeDocument, .documentCapabilities:
            preconditionFailure("Metadata and document operations return before this Vision request path")
        }
        try cancellation.check()
        let filtered = result.observations.filter { $0.confidence >= (options.minimumConfidence ?? 0) }
        result.totalObservations = filtered.count
        result.observations = options.limit.map { Array(filtered.prefix($0)) } ?? filtered
        result.truncated = result.observations.count < filtered.count
        if options.operation == .recognizeText { result.text = result.observations.compactMap(\.text).joined(separator: "\n") }
        return result
    }


    /// A caller-selected revision is exact. When no revision was selected, an
    /// empty/failed native model may be retried with earlier revisions advertised
    /// by this SDK. Each retry still uses Vision, the same immutable image, ROI,
    /// requested symbologies and cancellation owner. No confidence is fabricated.
    private static func detectBarcodes(
        options: HanlinVisionOperationRequest,
        handler: VNImageRequestHandler,
        cancellation: HanlinAppleVisionCancellation
    ) throws -> (revision: Int, observations: [VNBarcodeObservation], warnings: [String]) {
        let initial = VNDetectBarcodesRequest()
        try configure(initial, options: options)
        let initialRevision = initial.revision

        func selectSymbologies(_ request: VNDetectBarcodesRequest, isInitial: Bool) throws -> Bool {
            // Setting revision resets symbologies; this always runs afterwards.
            if let names = options.symbologies {
                let supported = try request.supportedSymbologies()
                var selected: [VNBarcodeSymbology] = []
                for name in names {
                    guard let value = supported.first(where: { $0.rawValue == name }) else {
                        if !isInitial { return false }
                        throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_barcode_symbology:\(name)")
                    }
                    selected.append(value)
                }
                request.symbologies = selected
            }
            if let value = options.coalesceCompositeSymbologies {
                request.coalesceCompositeSymbologies = value
            }
            return true
        }

        _ = try selectSymbologies(initial, isInitial: true)
        var warnings: [String] = []
        var attempted: [Int] = []
        func run(_ request: VNDetectBarcodesRequest) throws -> [VNBarcodeObservation] {
            try cancellation.check()
            attempted.append(request.revision)
            for warning in try configureSimulatorComputeDevices(request) where !warnings.contains(warning) {
                warnings.append(warning)
            }
            try cancellation.bind(request)
            try handler.perform([request])
            try cancellation.check()
            guard let observations = request.results else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_barcode_results_unavailable")
            }
            return observations
        }
        func recordFailure(_ error: Error, revision: Int) throws {
            try cancellation.check()
            if error is CancellationError { throw error }
            let native = error as NSError
            warnings.append("Native barcode revision \(revision) failed (\(native.domain):\(native.code)).")
        }

        var successfulEmptyRevision: Int?
        var initialFailure: Error?
        do {
            let observations = try run(initial)
            if options.revision != nil || !observations.isEmpty {
                return (initialRevision, observations, warnings)
            }
            successfulEmptyRevision = initialRevision
        } catch {
            if options.revision != nil { throw error }
            try recordFailure(error, revision: initialRevision)
            initialFailure = error
        }

        for revision in VNDetectBarcodesRequest.supportedRevisions.sorted(by: >) where revision < initialRevision {
            try cancellation.check()
            let candidate = VNDetectBarcodesRequest()
            candidate.revision = revision
            try configure(candidate, options: options) // no revision override; preserves the same ROI
            do {
                // Never silently remove a caller-requested barcode format.
                guard try selectSymbologies(candidate, isInitial: false) else { continue }
                let observations = try run(candidate)
                if !observations.isEmpty {
                    warnings.append("Native barcode revision fallback: \(initialRevision) -> \(revision). requestRevision identifies the algorithm that produced these observations.")
                    return (revision, observations, warnings)
                }
                if successfulEmptyRevision == nil { successfulEmptyRevision = revision }
            } catch {
                try recordFailure(error, revision: revision)
            }
        }
        if let revision = successfulEmptyRevision {
            if attempted.count > 1 {
                warnings.append("Native barcode revisions attempted with no detections: \(attempted.map(String.init).joined(separator: ", ")). requestRevision identifies the first successful empty native result.")
            }
            return (revision, [], warnings)
        }
        throw initialFailure ?? HanlinAppleDeviceServiceError.invalidRequest("vision_barcode_results_unavailable")
    }

    private static func configure(_ request: VNImageBasedRequest, options: HanlinVisionOperationRequest) throws {
        if let revision = options.revision {
            guard type(of: request).supportedRevisions.contains(revision) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_request_revision")
            }
            if request.revision != revision { request.revision = revision }
        }
        if let region = options.region {
            request.regionOfInterest = CGRect(x: region.x, y: 1 - region.y - region.height,
                                               width: region.width, height: region.height)
        }
    }

    /// Simulators can advertise a host GPU that a particular Vision inference
    /// context cannot initialize. Use the public per-stage device capability
    /// query and select a real supported CPU; keep the installed request revision.
    /// Physical devices retain native automatic acceleration.
    private static func configureSimulatorComputeDevices(_ request: VNRequest) throws -> [String] {
        #if targetEnvironment(simulator)
        let stages = try request.supportedComputeStageDevices
        var selected: [String] = []
        var automatic: [String] = []
        for (stage, devices) in stages {
            if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                request.setComputeDevice(cpu, for: stage)
                selected.append(stage.rawValue)
            } else { automatic.append(stage.rawValue) }
        }
        var notes: [String] = []
        if !selected.isEmpty {
            notes.append("Simulator Vision execution uses native advertised CPU devices for stages: " + selected.sorted().joined(separator: ", "))
        }
        if !automatic.isEmpty {
            notes.append("No CPU device is advertised for simulator stages; native automatic selection remains: " + automatic.sorted().joined(separator: ", "))
        }
        return notes
        #else
        return []
        #endif
    }

    static func resolveLanguages(_ requested: [String], supported: [String]) throws -> [String] {
        var resolved: [String] = []
        for language in requested {
            let value = supported.first(where: { $0.caseInsensitiveCompare(language) == .orderedSame }) ??
                (!language.contains("-") && !language.contains("_") ?
                    supported.first(where: { Locale(identifier: $0).language.languageCode?.identifier == language.lowercased() }) : nil)
            guard let value else { throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_language:\(language)") }
            if !resolved.contains(value) { resolved.append(value) }
        }
        return resolved
    }

    struct Prepared {
        let handler: VNImageRequestHandler
        let info: HanlinAppleVisionImageInfo
        let resource: HanlinAppleResourceSnapshot
        let orientation: CGImagePropertyOrientation
        let downsampledImage: CGImage?
    }

    static func prepare(input: HanlinAppleVisionInput?, base64: String?, orientation: Int?,
                        maximumDimension: Int?, admission: inout HanlinAppleVisionInputAdmission,
                        cancellation: HanlinAppleVisionCancellation) throws -> Prepared {
        try cancellation.check()
        let maximum = try admission.maximumNextReadByteCount()
        let originalInput: HanlinAppleResourceInput
        if let input { originalInput = input }
        else {
            guard let base64 else {
                throw HanlinAppleDeviceServiceError.invalidRequest("invalid_vision_image_base64")
            }
            originalInput = .data(try admission.inlineData(base64))
        }
        let resource = try HanlinAppleResourceAccess.snapshot(originalInput, maximumByteCount: maximum,
            checkCancellation: cancellation.check)
        var preparedSuccessfully = false
        defer { if !preparedSuccessfully { resource.cleanup() } }
        try cancellation.check()
        let byteCount: Int
        switch resource.input {
        case .data(let data): byteCount = data.count
        case .fileURL(let url):
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size >= 0 else {
                throw HanlinAppleVisionInputBudget.invalid("snapshot_size_unavailable")
            }
            byteCount = size
        }
        try admission.recordByteCount(byteCount)
        let source: CGImageSource?
        switch resource.input {
        case .data(let data): source = CGImageSourceCreateWithData(data as CFData, nil)
        case .fileURL(let url): source = CGImageSourceCreateWithURL(url as CFURL, nil)
        }
        try cancellation.check()
        guard let source,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_or_unsupported_vision_image")
        }
        let orientationNumber = orientation ?? (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        guard (1...8).contains(orientationNumber),
              let orientation = CGImagePropertyOrientation(rawValue: UInt32(orientationNumber)) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_image_orientation_metadata")
        }
        let handler: VNImageRequestHandler
        var processedWidth = width; var processedHeight = height
        var downsampledImage: CGImage?
        if let maximumDimension {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: false,
                kCGImageSourceThumbnailMaxPixelSize: maximumDimension,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_image_downsampling_failed")
            }
            processedWidth = image.width; processedHeight = image.height
            downsampledImage = image
            handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
        } else {
            switch resource.input {
            case .data(let data): handler = VNImageRequestHandler(data: data, orientation: orientation, options: [:])
            case .fileURL(let url): handler = VNImageRequestHandler(url: url, orientation: orientation, options: [:])
            }
        }
        let rotated = [5, 6, 7, 8].contains(orientationNumber)
        preparedSuccessfully = true
        return .init(handler: handler, info: .init(
            pixelWidth: rotated ? processedHeight : processedWidth,
            pixelHeight: rotated ? processedWidth : processedHeight,
            orientation: orientationNumber, originalPixelWidth: width, originalPixelHeight: height,
            wasDownsampled: processedWidth < width || processedHeight < height), resource: resource,
            orientation: orientation, downsampledImage: downsampledImage)
    }

    static func rect(_ value: CGRect) -> HanlinAppleVisionRect {
        .init(x: value.minX, y: 1 - value.maxY, width: value.width, height: value.height)
    }

    static func point(_ value: CGPoint) -> HanlinAppleVisionPoint {
        .init(x: value.x, y: 1 - value.y)
    }

    private static func rectangle(_ value: VNRectangleObservation, kind: String, confidence: Double? = nil,
                                  within region: HanlinAppleVisionRect? = nil) -> HanlinAppleVisionObservation {
        // Barcode observations use coordinates relative to the oriented request region.
        let toFullImage = region.map {
            CGAffineTransform(a: $0.width, b: 0, c: 0, d: $0.height, tx: $0.x, ty: 1 - $0.y - $0.height)
        } ?? .identity
        var row = HanlinAppleVisionObservation(id: value.uuid, kind: kind, confidence: confidence ?? Double(value.confidence))
        row.bounds = rect(value.boundingBox.applying(toFullImage))
        row.corners = ["topLeft": point(value.topLeft.applying(toFullImage)), "topRight": point(value.topRight.applying(toFullImage)),
                       "bottomLeft": point(value.bottomLeft.applying(toFullImage)), "bottomRight": point(value.bottomRight.applying(toFullImage))]
        return row
    }

    private static func pointValues<S: Sequence>(_ values: S) -> [String: HanlinAppleVisionPoint] where S.Element == VNRecognizedPoint {
        Dictionary(uniqueKeysWithValues: values.map { value in
            (value.identifier.rawValue, HanlinAppleVisionPoint(x: value.x, y: 1 - value.y, confidence: Double(value.confidence)))
        })
    }

    private static func landmarkValues(_ value: VNFaceLandmarks2D, face: CGRect) -> [String: [HanlinAppleVisionPoint]] {
        let regions: [(String, VNFaceLandmarkRegion2D?)] = [
            ("allPoints", value.allPoints), ("faceContour", value.faceContour), ("leftEye", value.leftEye),
            ("rightEye", value.rightEye), ("leftEyebrow", value.leftEyebrow), ("rightEyebrow", value.rightEyebrow),
            ("nose", value.nose), ("noseCrest", value.noseCrest), ("medianLine", value.medianLine),
            ("outerLips", value.outerLips), ("innerLips", value.innerLips), ("leftPupil", value.leftPupil),
            ("rightPupil", value.rightPupil)
        ]
        var result: [String: [HanlinAppleVisionPoint]] = [:]
        for (name, region) in regions {
            guard let region else { continue }
            result[name] = region.normalizedPoints.map {
                .init(x: face.minX + $0.x * face.width, y: 1 - (face.minY + $0.y * face.height))
            }
        }
        return result
    }

    private static func cropOption(_ value: HanlinAppleVisionCropAndScale?) -> VNImageCropAndScaleOption {
        switch value ?? .scaleFill {
        case .centerCrop: .centerCrop
        case .scaleFit: .scaleFit
        case .scaleFill: .scaleFill
        }
    }

    private static func imageResult(_ buffer: CVPixelBuffer, kind: String) throws -> HanlinAppleVisionImageResult {
        let image = CIImage(cvPixelBuffer: buffer)
        guard let data = CIContext().pngRepresentation(of: image, format: .RGBA8,
                colorSpace: CGColorSpaceCreateDeviceRGB()) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_output_image_encoding_failed")
        }
        return .init(kind: kind, mimeType: "image/png", pixelWidth: CVPixelBufferGetWidth(buffer),
                     pixelHeight: CVPixelBufferGetHeight(buffer), dataBase64: data.base64EncodedString())
    }
}

/// The only cross-thread native operation is the public VNRequest.cancel().
/// Request ownership/installation is synchronized; observations remain worker-local.
final class HanlinAppleVisionCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var active: VNRequest?

    func bind(_ request: VNRequest) throws {
        lock.lock()
        let isCancelled = cancelled
        if !isCancelled { active = request }
        lock.unlock()
        if isCancelled { request.cancel(); throw CancellationError() }
    }

    func check() throws {
        lock.lock(); let isCancelled = cancelled; lock.unlock()
        if isCancelled { throw CancellationError() }
    }

    func failure(_ error: Error) -> Error {
        lock.lock(); let isCancelled = cancelled; lock.unlock()
        return isCancelled ? CancellationError() : error
    }

    func cancel() {
        lock.lock(); cancelled = true; let request = active; lock.unlock()
        request?.cancel()
    }
}
#endif
