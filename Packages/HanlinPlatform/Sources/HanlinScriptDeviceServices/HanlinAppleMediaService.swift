import Foundation
#if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
@preconcurrency import AVFoundation
import CoreMedia
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit
#endif

/// One AVFoundation implementation for host-authorized, immutable media inputs.
/// It never creates a capture/playback engine or a second artifact store.
public struct HanlinAppleMediaService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinMediaProgress) async -> Void
    public init() {}

    /// outputURL is a new destination already authorized by the original host.
    /// It is deliberately absent from the JSON request and response. The host
    /// registers the returned hash/size receipt in its existing artifact store.
    @concurrent
    public func execute(_ request: HanlinMediaRequest, inputs: [HanlinAppleResourceInput] = [],
                        outputURL: URL? = nil, frameOutputURLs: [URL] = [], progress: ProgressHandler? = nil) async throws -> HanlinMediaResult {
        try await execute(request, inputs: inputs, outputURL: outputURL, frameOutputURLs: frameOutputURLs,
            inputBudget: .standard, progress: progress)
    }

    /// A trusted caller may choose a different policy without putting limits or
    /// resource authority in JSON. The original native implementation is shared.
    @concurrent
    public func execute(_ request: HanlinMediaRequest, inputs: [HanlinAppleResourceInput] = [],
                        outputURL: URL? = nil, frameOutputURLs: [URL] = [],
                        inputBudget: HanlinAppleMediaInputBudget,
                        progress: ProgressHandler? = nil) async throws -> HanlinMediaResult {
        try Task.checkCancellation()
        try request.validate(externalInputCount: inputs.isEmpty ? nil : inputs.count, inputBudget: inputBudget)
        if request.operation == .extractFrames {
            guard outputURL == nil else { throw HanlinMediaRequest.invalid("frames_require_indexed_output_destinations") }
            if request.effectiveOutputMode == .file {
                guard frameOutputURLs.count == request.times?.count else {
                    throw HanlinMediaRequest.invalid("exactly_one_new_frame_destination_per_request_index_required")
                }
                guard frameOutputURLs.allSatisfy({ $0.isFileURL && !$0.hasDirectoryPath }),
                      Set(frameOutputURLs.map { $0.resolvingSymlinksInPath().standardizedFileURL }).count == frameOutputURLs.count else {
                    throw HanlinMediaRequest.invalid("frame_destinations_must_be_distinct_new_files")
                }
            } else if !frameOutputURLs.isEmpty {
                throw HanlinMediaRequest.invalid("inline_frames_disallow_file_destinations")
            }
        } else if !frameOutputURLs.isEmpty {
            throw HanlinMediaRequest.invalid("frame_destinations_require_extract_frames")
        }
        if request.operation.writesOutput && request.operation != .extractFrames {
            switch request.effectiveOutputMode {
            case .file:
                guard outputURL != nil else { throw HanlinAppleMediaError.outputDestinationRequired }
            case .inline:
                guard outputURL == nil else { throw HanlinMediaRequest.invalid("inline_output_disallows_file_destination") }
            }
        } else if outputURL != nil {
            throw HanlinMediaRequest.invalid("operation_does_not_write_output")
        }
        #if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
        #if !os(macOS)
        if request.allowsParallelizedExport != nil {
            throw HanlinMediaRequest.invalid("parallelized_export_is_a_macos_only_native_property")
        }
        #endif
        // Validate native metadata identifiers before opening any authorized input.
        for value in request.metadata ?? [] {
            let identifier = AVMetadataIdentifier(rawValue: value.identifier)
            guard AVMetadataItem.keySpace(forIdentifier: identifier) != nil,
                  AVMetadataItem.key(forIdentifier: identifier) != nil else {
                throw HanlinMediaRequest.invalid("invalid_native_metadata_identifier")
            }
        }
        let inputCount = inputs.isEmpty ? request.inputBase64!.count : inputs.count
        var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        var snapshots: [HanlinAppleResourceSnapshot] = []
        defer { snapshots.reversed().forEach { $0.cleanup() } }
        var assets: [AVURLAsset] = []
        await progress?(.init(stage: "reading_inputs", completedUnitCount: 0, totalUnitCount: inputCount))
        for index in 0..<inputCount {
            try Task.checkCancellation()
            // Decode one inline source only after prior actual reads have charged
            // their budgets. Do not materialize a second all-input Data array.
            let input: HanlinAppleResourceInput
            if inputs.isEmpty { input = .data(try admission.inlineData(request.inputBase64![index])) }
            else { input = inputs[index] }
            let kind: HanlinAppleMediaInputAdmission.SourceKind
            switch input {
            case .data(let data):
                kind = .inline
                try admission.validateByteCount(data.count, kind: kind)
            case .fileURL: kind = .file
            }
            let maximumByteCount = try admission.maximumNextReadByteCount(for: kind)
            let snapshot = try HanlinAppleResourceAccess.fileSnapshot(input,
                maximumByteCount: maximumByteCount, checkCancellation: { try Task.checkCancellation() })
            snapshots.append(snapshot)
            guard case .fileURL(let url) = snapshot.input else { throw HanlinMediaRequest.invalid("native_file_snapshot_required") }
            // The original helper already bounded the opened source and every
            // copied chunk. Charge the acquired immutable file's actual length,
            // without loading its body or trusting the original URL's size cache.
            let handle = try FileHandle(forReadingFrom: url)
            let actualLength: UInt64
            do { actualLength = try handle.seekToEnd(); try handle.close() }
            catch { try? handle.close(); throw error }
            guard let actualByteCount = Int(exactly: actualLength) else {
                throw HanlinMediaRequest.invalid("invalid_snapshot_byte_count")
            }
            try admission.recordByteCount(actualByteCount, kind: kind)
            try Task.checkCancellation()
            let type = try Self.snapshotMIMEType(url, original: input)
            assets.append(Self.nativeAsset(url: url, preciseTiming: request.preciseTiming ?? true, mimeType: type))
            await progress?(.init(stage: "reading_inputs", completedUnitCount: assets.count, totalUnitCount: inputCount))
        }
        try Task.checkCancellation()
        var result = HanlinMediaResult(operation: request.operation)
        switch request.operation {
        case .inspectAsset: result.asset = try await Self.assetInfo(assets[0])
        case .readMetadata: result.metadata = try await Self.metadata(assets[0], request: request)
        case .listTracks:
            let selected = try await Self.selectedTracks(assets[0], ids: request.trackIDs, mediaTypes: request.mediaTypes)
            for track in selected {
                try Task.checkCancellation()
                result.tracks.append(try await Self.trackInfo(track))
            }
        case .exportCapabilities: result.exportCapabilities = try await Self.exportCapabilities(assets[0], request: request, progress: progress)
        case .extractFrames:
            let protected = try await assets[0].load(.hasProtectedContent)
            guard !protected else { throw HanlinAppleMediaError.sourceProtected }
            return try await Self.extractFrames(assets[0], request: request, outputURLs: frameOutputURLs, progress: progress)
        case .exportAsset, .extractAudio, .compose:
            for asset in assets {
                if try await asset.load(.hasProtectedContent) { throw HanlinAppleMediaError.sourceProtected }
            }
            // export() owns the final cancellation boundary and commit receipt.
            // Do not turn a completed native file publication into cancellation.
            return try await Self.export(assets, request: request, outputURL: outputURL, progress: progress)
        }
        try Task.checkCancellation()
        return result
        #else
        throw HanlinAppleMediaError.frameworkUnavailable
        #endif
    }
}

#if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
extension HanlinAppleMediaService {
    static func nativeAsset(url: URL, preciseTiming: Bool, mimeType: String? = nil) -> AVURLAsset {
        var options: [String: Any] = [
            AVURLAssetPreferPreciseDurationAndTimingKey: preciseTiming,
            AVURLAssetReferenceRestrictionsKey: NSNumber(value: AVAssetReferenceRestrictions.forbidAll.rawValue)
        ]
        if let mimeType { options[AVURLAssetOverrideMIMETypeKey] = mimeType }
        return AVURLAsset(url: url, options: options)
    }

    /// Coordinated snapshots intentionally have opaque names. AVURLAsset needs
    /// a container hint for some self-contained files (notably QuickTime on iOS).
    static func snapshotMIMEType(_ url: URL, original: HanlinAppleResourceInput) throws -> String? {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let prefix = try file.read(upToCount: 12) ?? Data()
        func tag(_ start: Int, _ end: Int) -> String? {
            guard prefix.count >= end else { return nil }
            return String(data: prefix[start..<end], encoding: .ascii)
        }
        // ISO base media files identify their container using their ftyp brand.
        let first = tag(0, 4), box = tag(4, 8), kind = tag(8, 12)
        if box == "ftyp" {
            switch kind {
            case "qt  ": return UTType(AVFileType.mov.rawValue)?.preferredMIMEType
            case "M4A ", "M4B ", "M4P ": return UTType(AVFileType.m4a.rawValue)?.preferredMIMEType
            case "isom", "iso2", "mp41", "mp42", "avc1", "M4V ", "dash": return UTType(AVFileType.mp4.rawValue)?.preferredMIMEType
            default: break
            }
        }
        if first == "RIFF", kind == "WAVE" { return UTType(AVFileType.wav.rawValue)?.preferredMIMEType }
        if first == "caff" { return UTType(AVFileType.caf.rawValue)?.preferredMIMEType }
        if first == "FORM", kind == "AIFF" { return UTType(AVFileType.aiff.rawValue)?.preferredMIMEType }
        if first == "FORM", kind == "AIFC" { return UTType(AVFileType.aifc.rawValue)?.preferredMIMEType }
        if case .fileURL(let source) = original, let type = UTType(filenameExtension: source.pathExtension),
           type.conforms(to: .audiovisualContent) { return type.preferredMIMEType }
        return nil
    }

    static func nativeTime(_ value: HanlinMediaTimeInput) throws -> CMTime {
        try value.validate()
        let result: CMTime
        if let seconds = value.seconds { result = CMTime(seconds: seconds, preferredTimescale: 1_000_000_000) }
        else { result = CMTime(value: Int64(value.value!)!, timescale: value.timescale!) }
        guard result.isNumeric, result.seconds.isFinite else { throw HanlinAppleMediaError.nativeTimeUnavailable }
        return result
    }

    static func nativeRange(_ value: HanlinMediaTimeRangeInput) throws -> CMTimeRange {
        try value.validate()
        let range = try CMTimeRange(start: nativeTime(value.start), duration: nativeTime(value.duration))
        guard range.isValid, range.end.isNumeric, range.end.seconds.isFinite,
              CMTimeCompare(range.start, .zero) >= 0, CMTimeCompare(range.duration, .zero) > 0 else {
            throw HanlinAppleMediaError.nativeTimeUnavailable
        }
        return range
    }

    static func time(_ value: CMTime) -> HanlinMediaTime {
        let kind: String
        if !value.isValid { kind = "invalid" }
        else if value.isIndefinite { kind = "indefinite" }
        else if value.isPositiveInfinity { kind = "positiveInfinity" }
        else if value.isNegativeInfinity { kind = "negativeInfinity" }
        else if value.isNumeric { kind = "numeric" }
        else { kind = "unknown" }
        let seconds = value.seconds
        return .init(value: String(value.value), timescale: value.timescale, epoch: String(value.epoch),
                     flags: value.flags.rawValue, kind: kind, seconds: value.isNumeric && seconds.isFinite ? seconds : nil)
    }

    static func range(_ value: CMTimeRange) -> HanlinMediaTimeRange { .init(start: time(value.start), duration: time(value.duration)) }
    static func transform(_ value: CGAffineTransform) -> HanlinMediaTransform {
        .init(a: Double(value.a), b: Double(value.b), c: Double(value.c), d: Double(value.d), tx: Double(value.tx), ty: Double(value.ty))
    }
    static func nativeTransform(_ value: HanlinMediaTransform) -> CGAffineTransform {
        .init(a: value.a, b: value.b, c: value.c, d: value.d, tx: value.tx, ty: value.ty)
    }
    static func failure(_ error: any Error) -> HanlinMediaFailure {
        let value = error as NSError
        return .init(domain: value.domain, code: value.code, description: value.localizedDescription)
    }
    static func requireNumericPositive(_ value: CMTime) throws {
        guard value.isNumeric, value.seconds.isFinite, CMTimeCompare(value, .zero) > 0 else {
            throw HanlinAppleMediaError.nativeTimeUnavailable
        }
    }

    static func assetInfo(_ asset: AVAsset) async throws -> HanlinMediaAssetInfo {
        let duration = try await asset.load(.duration)
        let playable = try await asset.load(.isPlayable), readable = try await asset.load(.isReadable)
        let exportable = try await asset.load(.isExportable), composable = try await asset.load(.isComposable)
        let protected = try await asset.load(.hasProtectedContent)
        let precise = try await asset.load(.providesPreciseDurationAndTiming)
        let rate = try await asset.load(.preferredRate), volume = try await asset.load(.preferredVolume)
        let preferredTransform = try await asset.load(.preferredTransform)
        let formats = try await asset.load(.availableMetadataFormats)
        let tracks = try await asset.load(.tracks), groups = try await asset.load(.trackGroups)
        return .init(duration: time(duration), playable: playable, readable: readable, exportable: exportable,
                     composable: composable, hasProtectedContent: protected, providesPreciseDurationAndTiming: precise,
                     preferredRate: rate, preferredVolume: volume, preferredTransform: transform(preferredTransform),
                     metadataFormats: formats.map(\.rawValue), trackCount: tracks.count,
                     trackGroups: groups.map { $0.trackIDs.map(\.int32Value) })
    }

    static func selectedTracks(_ asset: AVAsset, ids: [Int32]?, mediaTypes: [String]?) async throws -> [AVAssetTrack] {
        let tracks = try await asset.load(.tracks)
        if let ids, !Set(ids).isSubset(of: Set(tracks.map(\.trackID))) { throw HanlinAppleMediaError.nativeTrackUnavailable }
        let wantedIDs = ids.map(Set.init), wantedTypes = mediaTypes.map(Set.init)
        return tracks.filter { (wantedIDs?.contains($0.trackID) ?? true) && (wantedTypes?.contains($0.mediaType.rawValue) ?? true) }
    }

    static func trackInfo(_ track: AVAssetTrack) async throws -> HanlinMediaTrack {
        let span = try await track.load(.timeRange)
        let enabled = try await track.load(.isEnabled), playable = try await track.load(.isPlayable)
        let decodable = try await track.load(.isDecodable), selfContained = try await track.load(.isSelfContained)
        let bytes = try await track.load(.totalSampleDataLength), scale = try await track.load(.naturalTimeScale)
        let rate = try await track.load(.estimatedDataRate)
        let language = try await track.load(.languageCode), extended = try await track.load(.extendedLanguageTag)
        let descriptions = try await track.load(.formatDescriptions)
        var value = HanlinMediaTrack(id: track.trackID, mediaType: track.mediaType.rawValue, timeRange: range(span),
            enabled: enabled, playable: playable, decodable: decodable, selfContained: selfContained,
            totalSampleDataLength: String(bytes), naturalTimeScale: scale, estimatedDataRate: rate,
            languageCode: language, extendedLanguageTag: extended, formats: descriptions.map(formatDescription))
        if track.mediaType == .video {
            let size = try await track.load(.naturalSize)
            value.naturalSize = .init(width: Double(size.width), height: Double(size.height))
            value.preferredTransform = transform(try await track.load(.preferredTransform))
            value.nominalFrameRate = try await track.load(.nominalFrameRate)
            value.minFrameDuration = time(try await track.load(.minFrameDuration))
        } else if track.mediaType == .audio { value.preferredVolume = try await track.load(.preferredVolume) }
        return value
    }

    static func formatDescription(_ value: CMFormatDescription) -> HanlinMediaFormatDescription {
        let type = CMFormatDescriptionGetMediaType(value)
        var result = HanlinMediaFormatDescription(mediaType: fourCC(type), mediaSubType: fourCC(CMFormatDescriptionGetMediaSubType(value)))
        if type == kCMMediaType_Audio, let audio = CMAudioFormatDescriptionGetStreamBasicDescription(value)?.pointee {
            result.audioSampleRate = audio.mSampleRate; result.audioChannels = audio.mChannelsPerFrame
            result.audioBitsPerChannel = audio.mBitsPerChannel; result.audioBytesPerFrame = audio.mBytesPerFrame
            result.audioFormatFlags = audio.mFormatFlags
        }
        if type == kCMMediaType_Video {
            let size = CMVideoFormatDescriptionGetDimensions(value)
            result.videoWidth = size.width; result.videoHeight = size.height
        }
        if let fields = CMFormatDescriptionGetExtensions(value) as? [String: Any] {
            if JSONSerialization.isValidJSONObject(fields), let bytes = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) {
                result.extensionsJSON = String(data: bytes, encoding: .utf8)
            } else {
                // Native dictionaries can contain opaque CFData or CF objects.
                // Preserve an explicit diagnostic value rather than inventing JSON types.
                result.extensionsDescription = String(describing: fields)
            }
        }
        return result
    }

    static func fourCC(_ value: FourCharCode) -> String {
        let bytes: [UInt8] = [UInt8((value >> 24) & 255), UInt8((value >> 16) & 255), UInt8((value >> 8) & 255), UInt8(value & 255)]
        return bytes.allSatisfy({ (32...126).contains($0) }) ? String(bytes: bytes, encoding: .ascii)! : String(format: "0x%08x", value)
    }

    static func metadata(_ asset: AVAsset, request: HanlinMediaRequest) async throws -> [HanlinMediaMetadata] {
        let available = try await asset.load(.availableMetadataFormats)
        let wanted = request.metadataFormats.map(Set.init)
        let identifiers = request.metadataIdentifiers.map(Set.init)
        var result: [HanlinMediaMetadata] = []
        for format in available where wanted?.contains(format.rawValue) ?? true {
            try Task.checkCancellation()
            var items = try await asset.loadMetadata(for: format)
            if let identifiers { items = items.filter { $0.identifier.map { identifiers.contains($0.rawValue) } ?? false } }
            if let languages = request.preferredLanguages {
                items = AVMetadataItem.metadataItems(from: items, filteredAndSortedAccordingToPreferredLanguages: languages)
            }
            for item in items {
                try Task.checkCancellation()
                result.append(try await metadataValue(item, format: format.rawValue, includeBinary: request.includeBinaryMetadata ?? false))
            }
        }
        return result
    }

    static func metadataValue(_ item: AVMetadataItem, format: String?, includeBinary: Bool) async throws -> HanlinMediaMetadata {
        var result = HanlinMediaMetadata(format: format, identifier: item.identifier?.rawValue,
            commonKey: item.commonKey?.rawValue, keySpace: item.keySpace?.rawValue,
            keyDescription: item.key.map { String(describing: $0) }, dataType: item.dataType,
            localeIdentifier: item.locale?.identifier, extendedLanguageTag: item.extendedLanguageTag,
            time: time(item.time), duration: time(item.duration))
        if let value = try await item.load(.value) {
            switch value {
            case let value as NSString: result.stringValue = value as String
            case let value as NSNumber:
                result.numberString = value.stringValue; result.numberObjCType = String(cString: value.objCType)
            case let value as NSDate:
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                result.dateValue = formatter.string(from: value as Date)
            case let value as NSData:
                let data = value as Data
                result.binaryByteCount = String(data.count)
                if includeBinary { result.dataBase64 = data.base64EncodedString() }
            default: result.valueDescription = String(describing: value)
            }
        }
        return result
    }

    static func nativeMetadata(_ values: [HanlinMediaMetadataInput]) -> [AVMetadataItem] {
        values.map { input in
            let result = AVMutableMetadataItem()
            result.identifier = AVMetadataIdentifier(rawValue: input.identifier)
            result.extendedLanguageTag = input.extendedLanguageTag
            result.locale = input.localeIdentifier.map(Locale.init(identifier:))
            result.dataType = input.dataType
            if let value = input.stringValue { result.value = value as NSString }
            else if let value = input.numberValue { result.value = NSNumber(value: value) }
            else if let value = input.dateValue { result.value = HanlinMediaMetadataInput.parseDate(value)! as NSDate }
            else if let value = input.dataBase64 { result.value = Data(base64Encoded: value)! as NSData }
            return result
        }
    }
}
#endif
