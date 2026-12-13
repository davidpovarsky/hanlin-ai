import Foundation
#if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage) && canImport(CoreGraphics)
@preconcurrency import Vision
import ImageIO
import CoreGraphics
import CoreML

extension HanlinAppleVisionService {
    /// One call-local native tracker; no camera, session registry, identity
    /// recognition, coordinate prediction, or persistent tracking engine.
    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    public func trackObject(_ options: HanlinAppleVisionTrackingRequest,
                            inputs: [HanlinAppleResourceInput] = [],
                            budget: HanlinAppleVisionTrackingBudget = .standard,
                            progress: (@Sendable (HanlinAppleVisionTrackingProgress) -> Void)? = nil) async throws -> HanlinAppleVisionTrackingResult {
        if let progress {
            return try await trackObject(options, inputs: inputs, budget: budget,
                streamingProgress: { event in progress(event) })
        }
        return try await trackObject(options, inputs: inputs, budget: budget, streamingProgress: nil)
    }

    /// The original native worker awaits each actual frame delivery before
    /// reading the next frame. The receiver must return cooperatively; no
    /// unjoined callback tasks or secondary tracking session are created.
    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    public func trackObject(_ options: HanlinAppleVisionTrackingRequest,
                            inputs: [HanlinAppleResourceInput] = [],
                            budget: HanlinAppleVisionTrackingBudget = .standard,
                            streamingProgress: (@Sendable (HanlinAppleVisionTrackingProgress) async -> Void)?) async throws -> HanlinAppleVisionTrackingResult {
        try Task.checkCancellation()
        let work = Task.detached(priority: .userInitiated) {
            try await Self.performTracking(options, inputs: inputs, budget: budget, progress: streamingProgress)
        }
        return try await withTaskCancellationHandler {
            do {
                let result = try await work.value
                try Task.checkCancellation()
                return result
            } catch {
                try Task.checkCancellation()
                throw error
            }
        } onCancel: { work.cancel() }
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    private static func performTracking(_ options: HanlinAppleVisionTrackingRequest,
                                        inputs: [HanlinAppleResourceInput],
                                        budget: HanlinAppleVisionTrackingBudget,
                                        progress: (@Sendable (HanlinAppleVisionTrackingProgress) async -> Void)?) async throws -> HanlinAppleVisionTrackingResult {
        try Task.checkCancellation()
        try options.validateResources(inputs, budget: budget)
        guard TrackObjectRequest.supportedRevisions.contains(.revision2) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_revision_unavailable")
        }
        let bounds = options.initialBounds
        let seed = DetectedObjectObservation(boundingBox: .init(x: bounds.x, y: 1 - bounds.y - bounds.height,
                                                                width: bounds.width, height: bounds.height))
        let tracker = TrackObjectRequest(detectedObject: seed, .revision2)
        var warnings: [String] = []
        #if targetEnvironment(simulator)
        var selectedStages: [String] = []
        for (stage, devices) in (tracker as any VisionRequest).supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                tracker.setComputeDevice(cpu, for: stage)
                selectedStages.append(String(describing: stage))
            }
        }
        if !selectedStages.isEmpty {
            warnings.append("Simulator tracking uses native advertised CPU stages: " + selectedStages.sorted().joined(separator: ", "))
        }
        #endif
        let count = options.inputsBase64?.count ?? inputs.count
        let minimumConfidence = options.minimumConfidence ?? 0
        var totalBytes = 0
        var frames: [HanlinAppleVisionTrackingFrame] = []
        frames.reserveCapacity(count)
        for index in 0..<count {
            try Task.checkCancellation()
            let input: HanlinAppleResourceInput
            if let encoded = options.inputsBase64 {
                input = .data(try HanlinAppleVisionTrackingRequest.decodeFrame(encoded[index], budget: budget))
            } else {
                input = inputs[index]
            }
            let prepared = try prepareTrackingFrame(input, orientation: options.orientations?[index] ?? nil,
                                                     budget: budget, totalBytes: &totalBytes)
            defer { prepared.resource.cleanup() }
            try Task.checkCancellation()
            let native = try await tracker.perform(on: prepared.image, orientation: prepared.orientation)
            try Task.checkCancellation()
            let observation: HanlinAppleVisionObservation?
            if let native {
                let confidence = Double(native.confidence)
                guard confidence.isFinite, (0...1).contains(confidence) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_native_confidence")
                }
                let rectangle = native.boundingBox.verticallyFlipped().cgRect
                guard [rectangle.minX, rectangle.minY, rectangle.width, rectangle.height].allSatisfy(\.isFinite) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_native_bounds")
                }
                var value = HanlinAppleVisionObservation(id: native.uuid, kind: "trackedObject", confidence: confidence)
                value.bounds = .init(x: rectangle.minX, y: rectangle.minY,
                                     width: rectangle.width, height: rectangle.height)
                observation = value
            } else {
                observation = nil
            }
            frames.append(.init(index: index,
                                status: .classify(confidence: observation?.confidence, minimumConfidence: minimumConfidence),
                                image: prepared.info, observation: observation))
            await progress?(.init(completedFrames: index + 1, totalFrames: count))
            try Task.checkCancellation()
        }
        return .init(operation: options.operation, requestRevision: 2, minimumConfidence: minimumConfidence,
                     totalFrames: count, completedFrames: frames.count, frames: frames, warnings: warnings)
    }

    private struct TrackingFrameInput {
        let resource: HanlinAppleResourceSnapshot
        let image: CGImage
        let orientation: CGImagePropertyOrientation
        let info: HanlinAppleVisionImageInfo
    }

    private static func prepareTrackingFrame(_ input: HanlinAppleResourceInput, orientation override: Int?,
                                              budget: HanlinAppleVisionTrackingBudget,
                                              totalBytes: inout Int) throws -> TrackingFrameInput {
        // Bound the original coordinated copy itself by this frame's remaining
        // share of the invocation budget, before opening the next source.
        let maximumCopyBytes = min(budget.maximumFrameBytes, budget.maximumTotalFrameBytes - totalBytes)
        guard maximumCopyBytes > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_encoded_byte_budget")
        }
        let resource = try HanlinAppleResourceAccess.snapshot(input, maximumByteCount: maximumCopyBytes,
                                                              checkCancellation: { try Task.checkCancellation() })
        do {
            try Task.checkCancellation()
            let source: CGImageSource?
            switch resource.input {
            case .data(let data):
                try budget.admitBytes(data.count, total: &totalBytes)
                source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
            case .fileURL(let url):
                guard let count = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_unknown_frame_size")
                }
                try budget.admitBytes(count, total: &totalBytes)
                source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
            }
            guard let source, CGImageSourceGetStatus(source) == .statusComplete,
                  CGImageSourceGetCount(source) == 1,
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_requires_one_decodable_image")
            }
            let width = try trackingDimension(properties[kCGImagePropertyPixelWidth])
            let height = try trackingDimension(properties[kCGImagePropertyPixelHeight])
            try budget.admitDimensions(width: width, height: height)
            let rawOrientation = override ?? (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
            guard (1...8).contains(rawOrientation),
                  let orientation = CGImagePropertyOrientation(rawValue: UInt32(rawOrientation)) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_image_orientation")
            }
            try Task.checkCancellation()
            guard let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_image_decode_failed")
            }
            try budget.admitDimensions(width: image.width, height: image.height)
            try Task.checkCancellation()
            return .init(resource: resource, image: image, orientation: orientation,
                         info: .init(pixelWidth: image.width, pixelHeight: image.height, orientation: rawOrientation,
                                     originalPixelWidth: width, originalPixelHeight: height, wasDownsampled: false))
        } catch {
            resource.cleanup()
            throw error
        }
    }

    private static func trackingDimension(_ value: Any?) throws -> Int {
        guard let number = value as? NSNumber else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_missing_image_dimensions")
        }
        let dimension = number.doubleValue
        guard dimension.isFinite, dimension > 0, dimension < Double(Int.max), dimension.rounded(.down) == dimension else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_image_dimensions")
        }
        return Int(dimension)
    }
}
#endif
