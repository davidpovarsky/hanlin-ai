import Foundation
#if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
@preconcurrency import AVFoundation
import AudioToolbox
import CoreMedia
import UniformTypeIdentifiers
#endif

extension HanlinAppleMediaService {
    /// Explicit conversion of one original host-authorized audio file. This
    /// never captures audio, opens a player/session, or changes another PCM API.
    @concurrent
    public func executeAudioConversion(_ request: HanlinMediaAudioConversionRequest,
                                       inputs: [HanlinAppleResourceInput] = [], outputURL: URL? = nil,
                                       progress: ProgressHandler? = nil) async throws -> HanlinMediaAudioConversionResult {
        try await executeAudioConversion(request, inputs: inputs, outputURL: outputURL,
            inputBudget: .standard, limits: .standard, progress: progress)
    }

    /// Limits and destinations are trusted Swift arguments, absent from JSON.
    @concurrent
    public func executeAudioConversion(_ request: HanlinMediaAudioConversionRequest,
                                       inputs: [HanlinAppleResourceInput] = [], outputURL: URL? = nil,
                                       inputBudget: HanlinAppleMediaInputBudget,
                                       limits: HanlinMediaAudioConversionLimits,
                                       progress: ProgressHandler? = nil) async throws -> HanlinMediaAudioConversionResult {
        try Task.checkCancellation()
        try limits.validate()
        try request.validate(externalInputCount: inputs.isEmpty ? nil : inputs.count, inputBudget: inputBudget)
        if request.operation == .capabilities {
            guard outputURL == nil else { throw HanlinMediaAudioConversionRequest.invalid("capabilities_disallow_destination") }
        } else if request.effectiveOutputMode == .file {
            guard outputURL != nil else { throw HanlinAppleMediaError.outputDestinationRequired }
        } else if outputURL != nil { throw HanlinMediaAudioConversionRequest.invalid("inline_disallows_destination") }

        #if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
        let deadline = ContinuousClock.now.advanced(by: .seconds(limits.timeoutSeconds))
        func check() throws {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw HanlinMediaAudioConversionRequest.invalid("deadline_exceeded") }
        }
        try check()
        var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        let input: HanlinAppleResourceInput
        if let supplied = inputs.first { input = supplied }
        else if let encoded = request.inputBase64?.first { input = .data(try admission.inlineData(encoded)) }
        else { throw HanlinMediaAudioConversionRequest.invalid("exactly_one_input_required") }
        let kind: HanlinAppleMediaInputAdmission.SourceKind
        switch input {
        case .data(let bytes): kind = .inline; try admission.validateByteCount(bytes.count, kind: kind)
        case .fileURL: kind = .file
        }
        let snapshot = try HanlinAppleResourceAccess.fileSnapshot(input,
            maximumByteCount: admission.maximumNextReadByteCount(for: kind), checkCancellation: check)
        defer { snapshot.cleanup() }
        guard case .fileURL(let sourceURL) = snapshot.input else {
            throw HanlinMediaAudioConversionRequest.invalid("file_snapshot_required")
        }
        let sourceBytes = try Self.audioFileByteCount(sourceURL)
        guard let sourceCount = Int(exactly: sourceBytes) else {
            throw HanlinMediaAudioConversionRequest.invalid("source_byte_count_overflow")
        }
        try admission.recordByteCount(sourceCount, kind: kind)
        await progress?(.init(stage: "reading_inputs", completedUnitCount: 1, totalUnitCount: 1))
        try check()

        let asset = Self.nativeAsset(url: sourceURL, preciseTiming: true,
            mimeType: try Self.audioSnapshotMIMEType(sourceURL, original: input))
        if try await asset.load(.hasProtectedContent) { throw HanlinAppleMediaError.sourceProtected }
        let tracks = try await asset.load(.tracks)
        guard tracks.count == 1, let track = tracks.first, track.mediaType == .audio else {
            throw HanlinMediaAudioConversionRequest.invalid("one_audio_track_only_required")
        }
        guard try await track.load(.isSelfContained) else {
            throw HanlinMediaAudioConversionRequest.invalid("self_contained_audio_required")
        }
        try check()
        // Inspect without decoding samples, then preserve an existing native PCM
        // representation (including Float64/Int32 precision) while reading.
        let probe = try AVAudioFile(forReading: sourceURL)
        let sourceFormat = probe.fileFormat
        let readCommon = Self.audioCommonFormat(sourceFormat.commonFormat) == nil
            ? AVAudioCommonFormat.pcmFormatFloat32 : sourceFormat.commonFormat
        probe.close()
        let reader = try AVAudioFile(forReading: sourceURL, commonFormat: readCommon,
                                     interleaved: sourceFormat.isInterleaved)
        defer { reader.close() }
        let inputFormat = reader.processingFormat
        try Self.requireAudioProcessingFormat(inputFormat)
        let sourceFrames = reader.length
        guard sourceFrames > 0, sourceFrames <= limits.maximumInputFrameCount else {
            throw HanlinMediaAudioConversionRequest.invalid("input_frame_limit_or_empty_audio")
        }
        let sourceDuration = Double(sourceFrames) / inputFormat.sampleRate
        guard sourceDuration.isFinite, sourceDuration <= limits.maximumDurationSeconds else {
            throw HanlinMediaAudioConversionRequest.invalid("input_duration_limit_exceeded")
        }
        let target = try Self.audioTargetFormat(request, source: inputFormat)
        try check()
        if request.operation == .capabilities {
            let converter = Self.audioConverter(request, input: inputFormat, output: target)
            let result = HanlinMediaAudioConversionResult(operation: request.operation,
                capabilities: Self.audioCapabilities(request, sourceFrames: sourceFrames, source: sourceFormat,
                    input: inputFormat, target: target, converter: converter, writerVerified: false),
                receipt: nil, warnings: [])
            try check()
            return result
        }

        let output = try HanlinAppleResourceOutput(newFileURL: outputURL)
        defer { output.cleanup() }
        let staged = output.fileURL(extension: request.container.rawValue)
        var settings = target.settings
        settings[AVAudioFileTypeKey] = request.container == .wav ? kAudioFileWAVEType : kAudioFileCAFType
        // Apple stores linear PCM files interleaved. Converter/processing-buffer
        // layout is independent and is reported separately in the receipt.
        settings[AVLinearPCMIsNonInterleaved] = false
        settings[AVLinearPCMIsBigEndianKey] = false
        let writer = try AVAudioFile(forWriting: staged, settings: settings,
            commonFormat: target.commonFormat, interleaved: target.isInterleaved)
        defer { writer.close() }
        try Self.requireAudioProcessingFormat(writer.processingFormat)
        let stored = writer.fileFormat.streamDescription.pointee
        let requestedFloat = request.targetFormat.commonFormat == .float32 || request.targetFormat.commonFormat == .float64
        guard Self.audioPCMCoordinatesMatch(writer.processingFormat, target),
              stored.mFormatID == kAudioFormatLinearPCM,
              stored.mBitsPerChannel == UInt32(request.targetFormat.commonFormat.bytesPerSample * 8),
              (stored.mFormatFlags & kAudioFormatFlagIsFloat != 0) == requestedFloat,
              writer.fileFormat.sampleRate == target.sampleRate,
              writer.fileFormat.channelCount == target.channelCount else {
            throw HanlinMediaAudioConversionRequest.invalid("native_writer_changed_requested_format")
        }
        guard let converter = Self.audioConverter(request, input: inputFormat, output: writer.processingFormat) else {
            throw HanlinMediaAudioConversionRequest.invalid("native_converter_unavailable")
        }
        let capacity = AVAudioFrameCount(limits.bufferFrameCount)
        guard let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: capacity),
              let outputBuffer = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else {
            throw HanlinMediaAudioConversionRequest.invalid("native_buffer_allocation_failed")
        }
        let maximumBytes = limits.maximumOutputBytes(for: request.effectiveOutputMode)
        try Self.requireAudioOutputSize(staged, maximum: maximumBytes)
        var readFrames: Int64 = 0, writtenFrames: Int64 = 0
        var inputError: (any Error)?
        var exhausted = false, noProgressCalls = 0
        while true {
            try check()
            let beforeRead = readFrames
            outputBuffer.frameLength = 0
            var nativeError: NSError?
            let status = converter.convert(to: outputBuffer, error: &nativeError) { packets, state in
                do {
                    try check()
                    let remaining = sourceFrames - readFrames
                    guard remaining > 0 else { exhausted = true; state.pointee = .endOfStream; return nil }
                    guard packets > 0 else { state.pointee = .noDataNow; return nil }
                    let count = AVAudioFrameCount(min(Int64(packets), min(Int64(capacity), remaining)))
                    // SDK27 reports an error for an over-EOF request. Never ask
                    // beyond the actual native length, even for the final block.
                    try reader.read(into: inputBuffer, frameCount: count)
                    guard inputBuffer.frameLength > 0, inputBuffer.frameLength <= count else {
                        throw HanlinMediaAudioConversionRequest.invalid("native_input_made_no_progress")
                    }
                    let next = readFrames.addingReportingOverflow(Int64(inputBuffer.frameLength))
                    guard !next.overflow, next.partialValue <= sourceFrames else {
                        throw HanlinMediaAudioConversionRequest.invalid("native_input_frame_overflow")
                    }
                    readFrames = next.partialValue
                    state.pointee = .haveData
                    // Refill only on the next callback, as required by Apple's
                    // input-buffer lifetime contract. No async task owns it.
                    return inputBuffer
                } catch {
                    if inputError == nil { inputError = error }
                    state.pointee = .endOfStream
                    return nil
                }
            }
            if let inputError { throw inputError }
            if let nativeError { throw nativeError }
            try check()
            guard status != .error else { throw HanlinMediaAudioConversionRequest.invalid("native_converter_failed_without_error") }
            let emitted = Int64(outputBuffer.frameLength)
            if emitted > 0 {
                let sum = writtenFrames.addingReportingOverflow(emitted)
                guard !sum.overflow, sum.partialValue <= limits.maximumOutputFrameCount,
                      Double(sum.partialValue) / converter.outputFormat.sampleRate <= limits.maximumDurationSeconds else {
                    throw HanlinMediaAudioConversionRequest.invalid("output_frame_or_duration_limit_exceeded")
                }
                let bytesPerFrame = Int64(request.targetFormat.commonFormat.bytesPerSample * request.targetFormat.channelCount)
                let pcmBytes = sum.partialValue.multipliedReportingOverflow(by: bytesPerFrame)
                guard !pcmBytes.overflow, pcmBytes.partialValue <= Int64(maximumBytes) else {
                    throw HanlinMediaAudioConversionRequest.invalid("output_byte_limit_exceeded")
                }
                try writer.write(from: outputBuffer)
                writtenFrames = sum.partialValue
                // Native container overhead is measured, not guessed. At most
                // one bounded write can precede this check; nothing over the
                // publication limit can be committed or returned inline.
                try Self.requireAudioOutputSize(staged, maximum: maximumBytes)
            }
            if emitted == 0 && readFrames == beforeRead && status != .endOfStream {
                noProgressCalls += 1
                guard noProgressCalls <= 2 else { throw HanlinMediaAudioConversionRequest.invalid("native_converter_made_no_progress") }
            } else { noProgressCalls = 0 }
            await progress?(.init(stage: "converting_audio", completedUnitCount: Int(exactly: readFrames),
                totalUnitCount: Int(exactly: sourceFrames), fractionCompleted: Double(readFrames) / Double(sourceFrames)))
            try check()
            if status == .endOfStream { break }
        }
        guard exhausted, readFrames == sourceFrames, writtenFrames > 0 else {
            throw HanlinMediaAudioConversionRequest.invalid("native_conversion_incomplete")
        }
        writer.close()
        try check()
        try Self.requireAudioOutputSize(staged, maximum: maximumBytes)
        let verified = try AVAudioFile(forReading: staged, commonFormat: converter.outputFormat.commonFormat,
                                       interleaved: converter.outputFormat.isInterleaved)
        defer { verified.close() }
        guard verified.length == writtenFrames,
              Self.audioPCMCoordinatesMatch(verified.processingFormat, converter.outputFormat),
              verified.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM else {
            throw HanlinMediaAudioConversionRequest.invalid("native_output_verification_failed")
        }
        let fileFormat = Self.audioFormatDescription(verified.fileFormat)
        let processingFormat = Self.audioFormatDescription(verified.processingFormat)
        let finalFrames = verified.length
        let finalRate = verified.fileFormat.sampleRate
        verified.close()
        let hash = try Self.hashFile(staged)
        guard hash.count <= UInt64(maximumBytes) else { throw HanlinMediaAudioConversionRequest.invalid("output_byte_limit_exceeded") }
        let type = request.container == .wav ? AVFileType.wav : AVFileType.caf
        let contentType = UTType(type.rawValue)?.preferredMIMEType ??
            Self.audioNativeMIMEType(request.container == .wav ? kAudioFileWAVEType : kAudioFileCAFType) ??
            "application/octet-stream"
        let inline: Data?
        if request.effectiveOutputMode == .inline {
            try check()
            inline = try Data(contentsOf: staged)
            guard UInt64(inline?.count ?? 0) == hash.count else {
                throw HanlinMediaAudioConversionRequest.invalid("inline_output_changed_during_read")
            }
        } else { inline = nil }
        var result = HanlinMediaAudioConversionResult(operation: request.operation,
            capabilities: Self.audioCapabilities(request, sourceFrames: sourceFrames, source: sourceFormat,
                input: inputFormat, target: converter.outputFormat, converter: converter, writerVerified: true),
            receipt: .init(committed: false, outputMode: request.effectiveOutputMode, fileType: type.rawValue,
                contentType: contentType, fileExtension: request.container.rawValue, byteCount: String(hash.count),
                sha256: hash.sha256, inputFramesRead: String(readFrames), outputFramesWritten: String(writtenFrames),
                verifiedFileFrameCount: String(finalFrames), duration: Self.audioDuration(frames: finalFrames, rate: finalRate),
                fileFormat: fileFormat, processingFormat: processingFormat, data: inline), warnings: [])
        await progress?(.init(stage: "audio_ready_to_commit", completedUnitCount: Int(exactly: writtenFrames),
            totalUnitCount: Int(exactly: writtenFrames), fractionCompleted: 1))
        try check()
        if request.effectiveOutputMode == .file {
            try output.commit(staged, checkCancellation: check)
            result.receipt?.committed = true
        }
        // No cancellation/deadline check after the exclusive commit. The caller
        // must receive an actual publication receipt, including late cancellation.
        await progress?(.init(stage: "completed", completedUnitCount: Int(exactly: writtenFrames),
            totalUnitCount: Int(exactly: writtenFrames), fractionCompleted: 1))
        if request.effectiveOutputMode == .inline { try check() }
        return result
        #else
        throw HanlinAppleMediaError.frameworkUnavailable
        #endif
    }
}

#if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
private extension HanlinAppleMediaService {
    /// An opaque CAF snapshot needs a MIME hint even when UTType has no MIME.
    /// This only asks Core Audio for the actual local file type and its native
    /// MIME registration. Every original restricted AVURLAsset check still runs;
    /// metadata failures do not grant admission or suppress native asset errors.
    static func audioSnapshotMIMEType(_ url: URL, original: HanlinAppleResourceInput) throws -> String? {
        if let mime = try snapshotMIMEType(url, original: original) { return mime }
        var file: AudioFileID?
        let status = AudioFileOpenURL(url as CFURL, .readPermission, 0, &file)
        guard status == noErr, let file else { return nil }
        defer { AudioFileClose(file) }
        var type: AudioFileTypeID = 0
        var size = UInt32(MemoryLayout<AudioFileTypeID>.size)
        guard AudioFileGetProperty(file, kAudioFilePropertyFileFormat, &size, &type) == noErr,
              size == UInt32(MemoryLayout<AudioFileTypeID>.size), type == kAudioFileCAFType else { return nil }
        return audioNativeMIMEType(type)
    }

    static func audioNativeMIMEType(_ type: AudioFileTypeID) -> String? {
        var nativeType = type
        var values: Unmanaged<CFArray>?
        var size = UInt32(MemoryLayout<Unmanaged<CFArray>?>.size)
        let status = AudioFileGetGlobalInfo(kAudioFileGlobalInfo_MIMETypesForType,
            UInt32(MemoryLayout<AudioFileTypeID>.size), &nativeType, &size, &values)
        // AudioFile.h transfers one retained CFArray to this caller.
        let names = values?.takeRetainedValue() as? [String]
        guard status == noErr else { return nil }
        return names?.first
    }

    static func audioCommonFormat(_ format: AVAudioCommonFormat) -> HanlinSoundPCMCommonFormat? {
        switch format {
        case .pcmFormatFloat32: .float32
        case .pcmFormatFloat64: .float64
        case .pcmFormatInt16: .int16
        case .pcmFormatInt32: .int32
        default: nil
        }
    }

    static func audioNativeCommonFormat(_ format: HanlinSoundPCMCommonFormat) -> AVAudioCommonFormat {
        switch format { case .float32: .pcmFormatFloat32; case .float64: .pcmFormatFloat64
        case .int16: .pcmFormatInt16; case .int32: .pcmFormatInt32 }
    }

    static func requireAudioProcessingFormat(_ format: AVAudioFormat) throws {
        guard let common = audioCommonFormat(format.commonFormat),
              format.streamDescription.pointee.mBytesPerFrame > 0 else {
            throw HanlinMediaAudioConversionRequest.invalid("native_processing_format_unavailable")
        }
        try HanlinMediaAudioConversionRequest.validateFormat(.init(sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount), commonFormat: common, interleaved: format.isInterleaved))
    }

    static func audioTargetFormat(_ request: HanlinMediaAudioConversionRequest, source: AVAudioFormat) throws -> AVAudioFormat {
        let target = request.targetFormat
        if let map = request.channelMap, !map.allSatisfy({ $0 < Int(source.channelCount) }) {
            throw HanlinMediaAudioConversionRequest.invalid("channel_map_source_out_of_range")
        }
        if target.channelCount != Int(source.channelCount), request.channelMap == nil, request.downmix != true {
            throw HanlinMediaAudioConversionRequest.invalid("channel_count_change_requires_map_or_downmix")
        }
        let result: AVAudioFormat?
        if target.channelCount > 2 {
            guard target.channelCount == Int(source.channelCount), let layout = source.channelLayout,
                  layout.channelCount == source.channelCount else {
                throw HanlinMediaAudioConversionRequest.invalid("multichannel_requires_original_layout_and_count")
            }
            result = AVAudioFormat(commonFormat: audioNativeCommonFormat(target.commonFormat),
                sampleRate: target.sampleRate, interleaved: target.interleaved, channelLayout: layout)
        } else {
            result = AVAudioFormat(commonFormat: audioNativeCommonFormat(target.commonFormat),
                sampleRate: target.sampleRate, channels: AVAudioChannelCount(target.channelCount), interleaved: target.interleaved)
        }
        guard let result else { throw HanlinMediaAudioConversionRequest.invalid("native_target_format_unavailable") }
        return result
    }

    static func audioConverter(_ request: HanlinMediaAudioConversionRequest,
                               input: AVAudioFormat, output: AVAudioFormat) -> AVAudioConverter? {
        guard let converter = AVAudioConverter(from: input, to: output) else { return nil }
        if let map = request.channelMap { converter.channelMap = map.map(NSNumber.init(value:)) }
        if let downmix = request.downmix { converter.downmix = downmix }
        if let dither = request.dither { converter.dither = dither }
        if let quality = request.quality {
            switch quality {
            case .minimum: converter.sampleRateConverterQuality = AVAudioQuality.min.rawValue
            case .low: converter.sampleRateConverterQuality = AVAudioQuality.low.rawValue
            case .medium: converter.sampleRateConverterQuality = AVAudioQuality.medium.rawValue
            case .high: converter.sampleRateConverterQuality = AVAudioQuality.high.rawValue
            case .maximum: converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
            }
        }
        if let algorithm = request.algorithm {
            switch algorithm {
            case .normal: converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Normal
            case .mastering: converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
            case .minimumPhase: converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_MinimumPhase
            }
        }
        return converter
    }

    static func audioFormatDescription(_ format: AVAudioFormat) -> HanlinMediaAudioFormatDescription {
        let stream = format.streamDescription.pointee
        return .init(sampleRate: stream.mSampleRate, formatID: stream.mFormatID, formatFlags: stream.mFormatFlags,
            bytesPerPacket: stream.mBytesPerPacket, framesPerPacket: stream.mFramesPerPacket,
            bytesPerFrame: stream.mBytesPerFrame, channelCount: stream.mChannelsPerFrame,
            bitsPerChannel: stream.mBitsPerChannel, commonFormat: audioCommonFormat(format.commonFormat),
            interleaved: format.isInterleaved, channelLayoutTag: format.channelLayout?.layoutTag,
            channelLayoutChannelCount: format.channelLayout?.channelCount,
            channelLayoutData: format.settings[AVChannelLayoutKey] as? Data)
    }

    static func audioCapabilities(_ request: HanlinMediaAudioConversionRequest, sourceFrames: Int64,
                                  source: AVAudioFormat, input: AVAudioFormat, target: AVAudioFormat,
                                  converter: AVAudioConverter?, writerVerified: Bool) -> HanlinMediaAudioConversionCapabilities {
        let settings = converter.map { value in
            HanlinMediaAudioConverterSettings(channelMap: value.channelMap.map(\.intValue), downmix: value.downmix,
                dither: value.dither, sampleRateConverterQuality: value.sampleRateConverterQuality,
                sampleRateConverterAlgorithm: value.sampleRateConverterAlgorithm, primeMethod: value.primeMethod.rawValue,
                leadingPrimeFrames: value.primeInfo.leadingFrames, trailingPrimeFrames: value.primeInfo.trailingFrames)
        }
        return .init(requestedTarget: request.targetFormat, requestedContainer: request.container,
            sourceFrameCount: String(sourceFrames), sourceFileFormat: audioFormatDescription(source),
            inputProcessingFormat: audioFormatDescription(input), targetProcessingFormat: audioFormatDescription(target),
            converterAvailable: converter != nil, fileWriterVerified: writerVerified, converterSettings: settings)
    }

    static func audioPCMCoordinatesMatch(_ lhs: AVAudioFormat, _ rhs: AVAudioFormat) -> Bool {
        lhs.commonFormat == rhs.commonFormat && lhs.sampleRate == rhs.sampleRate && lhs.channelCount == rhs.channelCount &&
            (lhs.channelCount == 1 || lhs.isInterleaved == rhs.isInterleaved)
    }

    static func audioDuration(frames: Int64, rate: Double) -> HanlinMediaTime {
        if let scale = Int32(exactly: rate), scale > 0 { return time(CMTime(value: frames, timescale: scale)) }
        return time(CMTime(seconds: Double(frames) / rate, preferredTimescale: 1_000_000_000))
    }

    static func audioFileByteCount(_ url: URL) throws -> UInt64 {
        let file = try FileHandle(forReadingFrom: url); defer { try? file.close() }
        return try file.seekToEnd()
    }

    static func requireAudioOutputSize(_ url: URL, maximum: Int) throws {
        guard try audioFileByteCount(url) <= UInt64(maximum) else {
            throw HanlinMediaAudioConversionRequest.invalid("output_byte_limit_exceeded")
        }
    }
}
#endif
