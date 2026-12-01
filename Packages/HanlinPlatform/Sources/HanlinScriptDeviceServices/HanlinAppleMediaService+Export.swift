import Foundation
#if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
@preconcurrency import AVFoundation
import CoreMedia
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit

extension HanlinAppleMediaService {
    static func exportCapabilities(_ asset: AVAsset, request: HanlinMediaRequest,
                                   progress: ProgressHandler?) async throws -> [HanlinMediaExportCapability] {
        let presets = request.presetName.map { [$0] } ?? AVAssetExportSession.allExportPresets()
        let fileType = request.fileType.map(AVFileType.init(rawValue:))
        var values: [HanlinMediaExportCapability] = []
        for (index, preset) in presets.enumerated() {
            try Task.checkCancellation()
            if await AVAssetExportSession.compatibility(ofExportPreset: preset, with: asset, outputFileType: fileType),
               let session = AVAssetExportSession(asset: asset, presetName: preset) {
                try await configureExport(session, request: request, metadataSource: nil)
                let supported = await session.compatibleFileTypes
                var value = HanlinMediaExportCapability(presetName: preset, fileTypes: supported.map(\.rawValue))
                if request.includeEstimates == true {
                    if let fileType { session.outputFileType = fileType }
                    do {
                        value.estimatedOutputFileLengthBytes = String(try await session.estimatedOutputFileLengthInBytes)
                        value.estimatedMaximumDuration = time(try await session.estimatedMaximumDuration)
                    } catch {
                        if Task.isCancelled || error is CancellationError { throw CancellationError() }
                        value.estimateFailure = failure(error)
                    }
                }
                values.append(value)
            }
            await progress?(.init(stage: "inspecting_export_capabilities", completedUnitCount: index + 1, totalUnitCount: presets.count))
        }
        try Task.checkCancellation()
        return values
    }

    static func export(_ assets: [AVURLAsset], request: HanlinMediaRequest, outputURL: URL?,
                       progress: ProgressHandler?) async throws -> HanlinMediaResult {
        let hasVideo: Bool
        if request.operation == .extractAudio { hasVideo = false }
        else if request.operation == .compose {
            var found = false
            for clip in request.clips! {
                let selected = try await selectedTracks(assets[clip.inputIndex], ids: clip.trackIDs, mediaTypes: clip.mediaTypes)
                if selected.contains(where: { $0.mediaType == .video }) { found = true; break }
            }
            hasVideo = found
        } else {
            let tracks = try await assets[0].loadTracks(withMediaType: .video)
            hasVideo = !tracks.isEmpty
        }
        let preset = request.presetName ?? (hasVideo ? AVAssetExportPresetHighestQuality : AVAssetExportPresetAppleM4A)
        let plan = try await exportPlan(assets, request: request, presetName: preset, progress: progress)
        guard let session = AVAssetExportSession(asset: plan.asset, presetName: preset) else {
            throw HanlinAppleMediaError.nativeExportUnavailable
        }
        try await configureExport(session, request: request, metadataSource: plan.metadataSource)
        session.audioMix = plan.audioMix; session.videoComposition = plan.videoComposition
        let supported = await session.compatibleFileTypes
        let requestedType = request.fileType.map(AVFileType.init(rawValue:))
        let preferred: [AVFileType] = hasVideo ? [.mp4, .mov] : [.m4a, .wav, .caf]
        guard let fileType = requestedType ?? preferred.first(where: { supported.contains($0) }) ?? supported.first,
              supported.contains(fileType),
              await AVAssetExportSession.compatibility(ofExportPreset: preset, with: plan.asset, outputFileType: fileType) else {
            throw HanlinAppleMediaError.nativeExportUnavailable
        }
        try Task.checkCancellation()
        let type = UTType(fileType.rawValue)
        let output = try HanlinAppleResourceOutput(newFileURL: outputURL)
        defer { output.cleanup() }
        let stagedURL = output.fileURL(extension: type?.preferredFilenameExtension)
        let stateStream = session.states(updateInterval: request.progressIntervalSeconds ?? 0.1)
        let observing = Task {
            for await state in stateStream {
                if Task.isCancelled { break }
                switch state {
                case .pending: await progress?(.init(stage: "pending"))
                case .waiting: await progress?(.init(stage: "waiting"))
                case .exporting(let value):
                    let fraction = value.fractionCompleted
                    await progress?(.init(stage: "exporting", fractionCompleted: fraction.isFinite ? fraction : nil))
                @unknown default: await progress?(.init(stage: "native_export_state"))
                }
            }
        }
        do {
            // This native async API cancels the underlying export when the
            // calling task is canceled, and returns after native termination.
            try await session.export(to: stagedURL, as: fileType)
        } catch {
            observing.cancel(); await observing.value
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw error
        }
        observing.cancel(); await observing.value
        try Task.checkCancellation()
        let exported = nativeAsset(url: stagedURL, preciseTiming: true)
        let duration = try await exported.load(.duration)
        let digest = try hashFile(stagedURL)
        var result = HanlinMediaResult(operation: request.operation)
        result.warnings = plan.warnings
        if let limit = request.fileLengthLimitBytes.flatMap(Int64.init), limit > 0,
           digest.count > UInt64(limit) {
            // AVFoundation explicitly documents this setting as an approximate
            // bound. Report the actual size; do not invent a strict native cap.
            result.warnings.append("AVFoundation exceeded its requested approximate fileLengthLimit. The receipt contains the actual byte count.")
        }
        var receipt = HanlinMediaExportReceipt(committed: false, outputMode: request.effectiveOutputMode,
            fileType: fileType.rawValue, contentType: type?.preferredMIMEType ?? "application/octet-stream",
            fileExtension: type?.preferredFilenameExtension, byteCount: String(digest.count), sha256: digest.sha256,
            presetName: preset, duration: time(duration))
        if request.effectiveOutputMode == .inline {
            receipt.data = try Data(contentsOf: stagedURL, options: .mappedIfSafe)
            try Task.checkCancellation()
        } else {
            await progress?(.init(stage: "committing", fractionCompleted: 1))
            try output.commit(stagedURL, checkCancellation: { try Task.checkCancellation() })
        }
        receipt.committed = true
        result.export = receipt
        // Completion is an acknowledgment, including if the observer cancels
        // during this callback after the new destination was already committed.
        await progress?(.init(stage: "completed", fractionCompleted: 1))
        return result
    }

    static func configureExport(_ session: AVAssetExportSession, request: HanlinMediaRequest,
                                metadataSource: AVAsset?) async throws {
        if let value = request.timeRange {
            let requested = try nativeRange(value)
            let duration = try await session.asset.load(.duration)
            if duration.isNumeric, CMTimeCompare(requested.end, duration) > 0 {
                throw HanlinMediaRequest.invalid("export_range_exceeds_asset_duration")
            }
            session.timeRange = requested
        }
        if let value = request.fileLengthLimitBytes { session.fileLengthLimit = Int64(value)! }
        if let value = request.optimizeForNetworkUse { session.shouldOptimizeForNetworkUse = value }
        if let value = request.multiplePasses { session.canPerformMultiplePassesOverSourceMediaData = value }
        #if os(macOS)
        if let value = request.allowsParallelizedExport { session.allowsParallelizedExport = value }
        #endif
        if let value = request.audioTimePitchAlgorithm { session.audioTimePitchAlgorithm = nativeAudioTimePitch(value) }
        if let value = request.audioTrackGroupHandling {
            session.audioTrackGroupHandling = value == .preserveAlternateTracks ? .preserveAlternateTracks : []
        }
        switch request.metadataPolicy ?? .preserve {
        case .preserve:
            if let metadataSource { session.metadata = try await metadataSource.load(.metadata) }
            // nil is the documented native preserve/translate behavior.
        case .removeAll: session.metadata = []
        case .removeUserData:
            let filter = AVMetadataItemFilter.forSharing()
            if let metadataSource {
                let items = try await metadataSource.load(.metadata)
                session.metadata = AVMetadataItem.metadataItems(from: items, filteredBy: filter)
            } else { session.metadataItemFilter = filter }
        case .replace: session.metadata = nativeMetadata(request.metadata!)
        case .merge:
            let original = try await (metadataSource ?? session.asset).load(.metadata)
            let new = nativeMetadata(request.metadata!)
            let identifiers = Set(new.compactMap { $0.identifier })
            session.metadata = original.filter { item in
                guard let identifier = item.identifier else { return true }
                return !identifiers.contains(identifier)
            } + new
        }
    }

    static func hashFile(_ url: URL) throws -> (count: UInt64, sha256: String) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256(), count: UInt64 = 0
        // A streaming IO buffer, not a file-size/product quota.
        while let bytes = try handle.read(upToCount: 64 * 1024), !bytes.isEmpty {
            try Task.checkCancellation()
            let increment = UInt64(bytes.count)
            let sum = count.addingReportingOverflow(increment)
            guard !sum.overflow else { throw HanlinMediaRequest.invalid("native_file_size_overflow") }
            count = sum.partialValue; hash.update(data: bytes)
        }
        try Task.checkCancellation()
        return (count, hash.finalize().map { String(format: "%02x", $0) }.joined())
    }

    static func extractFrames(_ asset: AVAsset, request: HanlinMediaRequest,
                              outputURLs: [URL], progress: ProgressHandler?) async throws -> HanlinMediaResult {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = request.applyPreferredTransform ?? true
        if let value = request.maximumSize { generator.maximumSize = CGSize(width: value.width, height: value.height) }
        if let value = request.toleranceBefore { generator.requestedTimeToleranceBefore = try nativeTime(value) }
        if let value = request.toleranceAfter { generator.requestedTimeToleranceAfter = try nativeTime(value) }
        if let value = request.apertureMode {
            switch value {
            case .cleanAperture: generator.apertureMode = .cleanAperture
            case .productionAperture: generator.apertureMode = .productionAperture
            case .encodedPixels: generator.apertureMode = .encodedPixels
            }
        }
        if let value = request.dynamicRangePolicy {
            generator.dynamicRangePolicy = value == .matchSource ? .matchSource : .forceSDR
        }
        let requested = try request.times!.map(nativeTime)
        // Only this cancellation API crosses the native object's executor.
        nonisolated(unsafe) let generatorForCancellingOnly = generator
        return try await withTaskCancellationHandler {
            var result = HanlinMediaResult(operation: request.operation)
            result.requestedFrameCount = requested.count
            var failed = 0
            do {
                for (index, requestedTime) in requested.enumerated() {
                    try Task.checkCancellation()
                    var frame = HanlinMediaFrame(requestIndex: index, requestedTime: time(requestedTime),
                                                 outputMode: request.effectiveOutputMode)
                    do {
                        let value = try await generator.image(at: requestedTime)
                        try Task.checkCancellation()
                        let encoded = try encodeFrame(value.image, encoding: request.imageEncoding ?? .png, quality: request.imageQuality)
                        frame.actualTime = time(value.actualTime)
                        frame.contentType = encoded.contentType; frame.width = encoded.width; frame.height = encoded.height
                        frame.bitsPerComponent = encoded.bits
                        frame.byteCount = String(encoded.data.count)
                        frame.sha256 = SHA256.hash(data: encoded.data).map { String(format: "%02x", $0) }.joined()
                        frame.fileExtension = encoded.fileExtension
                        if request.effectiveOutputMode == .inline {
                            try Task.checkCancellation()
                            frame.data = encoded.data
                        } else {
                            let output = try HanlinAppleResourceOutput(newFileURL: outputURLs[index])
                            defer { output.cleanup() }
                            let staged = output.fileURL(extension: encoded.fileExtension)
                            try encoded.data.write(to: staged, options: .atomic)
                            try output.commit(staged, checkCancellation: { try Task.checkCancellation() })
                        }
                        frame.committed = true
                    } catch {
                        if Task.isCancelled || error is CancellationError { throw CancellationError() }
                        failed += 1; frame.failure = failure(error)
                    }
                    // File-backed batches retain only receipts. The image bytes
                    // fall out of scope before the next native frame is decoded.
                    result.frames.append(frame)
                    await progress?(.init(stage: "frame", completedUnitCount: index + 1, totalUnitCount: requested.count, frame: frame))
                }
                if request.effectiveOutputMode == .inline { try Task.checkCancellation() }
            } catch {
                guard (Task.isCancelled || error is CancellationError),
                      request.effectiveOutputMode == .file,
                      result.frames.contains(where: \.committed) else { throw error }
                // Earlier per-frame commits cannot be rolled back or hidden by
                // a later cancellation. Return exactly their observed receipts.
                result.completionStatus = "cancelled"; result.cancelled = true
                return result
            }
            result.completionStatus = failed == 0 ? "completed" : (failed == requested.count ? "failed" : "partial")
            return result
        } onCancel: { generatorForCancellingOnly.cancelAllCGImageGeneration() }
    }

    static func encodeFrame(_ image: CGImage, encoding: HanlinMediaImageEncoding,
                            quality: Double?) throws -> (data: Data, contentType: String, fileExtension: String?, width: Int, height: Int, bits: Int?) {
        let type: UTType
        switch encoding { case .png: type = .png; case .jpeg: type = .jpeg; case .heic: type = .heic }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw HanlinAppleMediaError.nativeImageEncodingUnavailable
        }
        var options: [CFString: Any] = [:]
        if let quality { options[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination),
              let source = CGImageSourceCreateWithData(data, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else {
            throw HanlinAppleMediaError.nativeImageEncodingUnavailable
        }
        return (data as Data, type.preferredMIMEType ?? "application/octet-stream", type.preferredFilenameExtension, width, height,
                (properties[kCGImagePropertyDepth] as? NSNumber)?.intValue)
    }
}
#endif
