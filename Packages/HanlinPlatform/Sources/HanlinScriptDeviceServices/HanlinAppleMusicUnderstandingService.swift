import Foundation
#if canImport(MusicUnderstanding) && canImport(AVFoundation)
import MusicUnderstanding
@preconcurrency import AVFoundation
import CoreMedia
#endif

/// Uses one call-owned native session and the existing host-authorized resource
/// path. It neither records audio nor introduces a model or playback engine.
public struct HanlinAppleMusicUnderstandingService: Sendable {
    public init() {}

    @concurrent
    public func execute(_ request: HanlinMusicUnderstandingRequest,
                        input: HanlinAppleResourceInput? = nil) async throws -> HanlinMusicUnderstandingResult {
        try Task.checkCancellation()
        try request.validate(externalAudioProvided: input != nil)
        var result = HanlinMusicUnderstandingResult(operation: request.operation)
        if request.operation == .capabilities {
            result.capabilities = Self.capabilities
            return result
        }
        #if canImport(MusicUnderstanding) && canImport(AVFoundation)
        if #available(macOS 27.0, iOS 27.0, *) {
            let original: HanlinAppleResourceInput
            if let input { original = input }
            else if let bytes = request.audioBase64 { original = .data(try HanlinMusicUnderstandingRequest.bytes(bytes)) }
            else { throw HanlinMusicUnderstandingRequest.invalid("audio_required") }
            let snapshot = try HanlinAppleResourceAccess.fileSnapshot(original, checkCancellation: { try Task.checkCancellation() })
            defer { snapshot.cleanup() }
            guard case .fileURL(let url) = snapshot.input,
                  let analyses = request.analyses else { throw HanlinMusicUnderstandingRequest.invalid("authorized_audio_and_analyses_required") }
            let asset = HanlinAppleMediaService.nativeAsset(url: url, preciseTiming: true,
                mimeType: try HanlinAppleMediaService.snapshotMIMEType(url, original: original))
            if try await asset.load(.hasProtectedContent) { throw HanlinAppleMusicUnderstandingError.protectedContent }
            try Task.checkCancellation()
            let session = try await MusicUnderstandingSession(asset: asset)
            let native = try await withTaskCancellationHandler {
                do {
                    try Task.checkCancellation()
                    let output = try await session.analyze(for: Set(analyses.map(Self.nativeAnalysis)))
                    try Task.checkCancellation()
                    return output
                } catch {
                    await session.cancel()
                    throw error
                }
            } onCancel: {
                Task { await session.cancel() }
            }
            // Keep the snapshot until native analysis has actually completed or
            // thrown. A cancellation request alone does not release its input.
            try Task.checkCancellation()
            result.requestedAnalyses = analyses
            result.result = Self.analysisValue(native)
            return result
        }
        #endif
        throw HanlinAppleMusicUnderstandingError.frameworkUnavailable
    }

    static var capabilities: HanlinMusicUnderstandingCapabilities {
        #if canImport(MusicUnderstanding) && canImport(AVFoundation)
        if #available(macOS 27.0, iOS 27.0, *) {
            return .init(apiAvailable: true, declaredAnalyses: HanlinMusicAnalysis.allCases,
                minimumOSVersion: "27.0", modelReadiness: "notExposedByNativeAPI", unavailableReason: nil)
        }
        #endif
        return .init(apiAvailable: false, declaredAnalyses: [], minimumOSVersion: "27.0",
            modelReadiness: "notExposedByNativeAPI", unavailableReason: "MusicUnderstanding_requires_OS_27_and_the_public_framework")
    }
}

#if canImport(MusicUnderstanding) && canImport(AVFoundation)
@available(macOS 27.0, iOS 27.0, *)
extension HanlinAppleMusicUnderstandingService {
    static func nativeAnalysis(_ value: HanlinMusicAnalysis) -> AnalysisType {
        switch value {
        case .instrumentActivity: .instrumentActivity
        case .loudness: .loudness
        case .pace: .pace
        case .rhythm: .rhythm
        case .structure: .structure
        case .key: .key
        }
    }

    static func time(_ value: CMTime) -> HanlinMusicAnalysisTime {
        .init(value: value.value, timescale: value.timescale, epoch: value.epoch,
              flags: value.flags.rawValue, seconds: value.seconds.isFinite ? value.seconds : nil)
    }

    static func range(_ value: CMTimeRange) -> HanlinMusicAnalysisRange {
        .init(start: time(value.start), duration: time(value.duration))
    }

    static func timed(_ value: MusicUnderstandingSession.TimedValue<Float>) -> HanlinMusicTimedScalar {
        .init(time: time(value.time), value: .init(Double(value.value)))
    }

    static func analysisValue(_ value: MusicUnderstandingSession.SessionResult) -> HanlinMusicUnderstandingAnalysisResult {
        var result = HanlinMusicUnderstandingAnalysisResult()
        if let instruments = value.instrumentActivity {
            result.instrumentActivity = .init(
                ranges: Dictionary(uniqueKeysWithValues: instruments.ranges.map { ($0.key.rawValue, $0.value.map(range)) }),
                activity: Dictionary(uniqueKeysWithValues: instruments.activity.map { ($0.key.rawValue, $0.value.map(timed)) }))
        }
        if let loudness = value.loudness {
            result.loudness = .init(integrated: timed(loudness.integrated), momentary: loudness.momentary.map(timed),
                shortTerm: loudness.shortTerm.map(timed), peak: timed(loudness.peak))
        }
        if let pace = value.pace {
            result.pace = pace.ranges.map { .init(range: range($0.range), value: .init($0.value)) }
        }
        if let rhythm = value.rhythm {
            result.rhythm = .init(beats: rhythm.beats.map(time), bars: rhythm.bars.map(time),
                beatsPerMinute: rhythm.beatsPerMinute.map { .init(Double($0)) })
        }
        if let structure = value.structure {
            result.structure = .init(sections: structure.sections.map(range), segments: structure.segments.map(range),
                                    phrases: structure.phrases.map(range))
        }
        if let key = value.key {
            result.key = key.ranges.map { .init(range: range($0.range), tonic: $0.value.tonic.rawValue, mode: $0.value.mode.rawValue) }
        }
        return result
    }
}
#endif
