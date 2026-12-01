import Foundation
#if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
@preconcurrency import AVFoundation
import CoreMedia
import CoreGraphics

extension HanlinAppleMediaService {
    struct NativeExportPlan {
        var asset: AVAsset
        var metadataSource: AVAsset?
        var audioMix: AVAudioMix?
        var videoComposition: AVVideoComposition?
        var warnings: [String] = []
    }

    static func exportPlan(_ assets: [AVURLAsset], request: HanlinMediaRequest,
                           presetName: String, progress: ProgressHandler?) async throws -> NativeExportPlan {
        if request.operation == .exportAsset { return .init(asset: assets[0]) }
        let clips: [HanlinMediaCompositionClip]
        if request.operation == .extractAudio {
            let sourceTracks = try await selectedTracks(assets[0], ids: request.trackIDs, mediaTypes: request.mediaTypes)
            let audioTracks = sourceTracks.filter { $0.mediaType == .audio }
            guard !audioTracks.isEmpty else { throw HanlinAppleMediaError.nativeTrackUnavailable }
            if let ids = request.trackIDs, !Set(ids).isSubset(of: Set(audioTracks.map(\.trackID))) {
                throw HanlinMediaRequest.invalid("extract_audio_requires_audio_track_ids")
            }
            var clip = HanlinMediaCompositionClip(inputIndex: 0)
            clip.trackIDs = audioTracks.map(\.trackID); clip.mediaTypes = [AVMediaType.audio.rawValue]
            clips = [clip]
        } else { clips = request.clips! }
        let composition = AVMutableComposition()
        var audioParameters: [AVAudioMixInputParameters] = []
        var cursor = CMTime.zero
        var insertedCount = 0
        var containsVideo = false
        for (clipIndex, clip) in clips.enumerated() {
            try Task.checkCancellation()
            let source = assets[clip.inputIndex]
            let sourceDuration = try await source.load(.duration)
            try requireNumericPositive(sourceDuration)
            let sourceRange = try clip.sourceRange.map(nativeRange) ?? CMTimeRange(start: .zero, duration: sourceDuration)
            guard CMTimeCompare(sourceRange.end, sourceDuration) <= 0 else {
                throw HanlinMediaRequest.invalid("clip_range_exceeds_source_duration")
            }
            let start = try clip.targetStart.map(nativeTime) ?? cursor
            let duration = try clip.targetDuration.map(nativeTime) ?? sourceRange.duration
            try requireNumericPositive(duration)
            let destinationRange = CMTimeRange(start: start, duration: duration)
            guard destinationRange.isValid, destinationRange.end.isNumeric, destinationRange.end.seconds.isFinite else {
                throw HanlinAppleMediaError.nativeTimeUnavailable
            }
            let tracks = try await selectedTracks(source, ids: clip.trackIDs, mediaTypes: clip.mediaTypes)
            guard !tracks.isEmpty else { throw HanlinAppleMediaError.nativeTrackUnavailable }
            if clip.volume != nil && !tracks.contains(where: { $0.mediaType == .audio }) {
                throw HanlinMediaRequest.invalid("clip_volume_requires_audio")
            }
            if clip.transform != nil && !tracks.contains(where: { $0.mediaType == .video }) {
                throw HanlinMediaRequest.invalid("clip_transform_requires_video")
            }
            var insertedForClip = 0
            for track in tracks {
                try Task.checkCancellation()
                let trackRange = try await track.load(.timeRange)
                let overlap = CMTimeRangeGetIntersection(sourceRange, otherRange: trackRange)
                guard overlap.isValid, overlap.duration.isNumeric, CMTimeCompare(overlap.duration, .zero) > 0 else { continue }
                let mappedStart = CMTimeMapTimeFromRangeToRange(overlap.start, fromRange: sourceRange, toRange: destinationRange)
                let mappedDuration = CMTimeMapDurationFromRangeToRange(overlap.duration, fromRange: sourceRange, toRange: destinationRange)
                try requireNumericPositive(mappedDuration)
                guard mappedStart.isNumeric, mappedStart.seconds.isFinite, CMTimeCompare(mappedStart, .zero) >= 0,
                      let output = composition.addMutableTrack(withMediaType: track.mediaType,
                                                               preferredTrackID: kCMPersistentTrackID_Invalid) else {
                    throw HanlinAppleMediaError.nativeCompositionUnavailable
                }
                try output.insertTimeRange(overlap, of: track, at: mappedStart)
                if CMTimeCompare(overlap.duration, mappedDuration) != 0 {
                    output.scaleTimeRange(CMTimeRange(start: mappedStart, duration: overlap.duration), toDuration: mappedDuration)
                }
                output.isEnabled = try await track.load(.isEnabled)
                let scale = try await track.load(.naturalTimeScale)
                if scale > 0 { output.naturalTimeScale = scale }
                output.languageCode = try await track.load(.languageCode)
                output.extendedLanguageTag = try await track.load(.extendedLanguageTag)
                if track.mediaType == .video {
                    containsVideo = true
                    if let value = clip.transform { output.preferredTransform = nativeTransform(value) }
                    else { output.preferredTransform = try await track.load(.preferredTransform) }
                } else if track.mediaType == .audio {
                    output.preferredVolume = try await track.load(.preferredVolume)
                    if let volume = clip.volume {
                        let parameters = AVMutableAudioMixInputParameters(track: output)
                        parameters.setVolume(volume, at: mappedStart)
                        if let algorithm = request.audioTimePitchAlgorithm { parameters.audioTimePitchAlgorithm = nativeAudioTimePitch(algorithm) }
                        audioParameters.append(parameters)
                    }
                }
                insertedCount += 1; insertedForClip += 1
            }
            guard insertedForClip > 0 else { throw HanlinAppleMediaError.nativeTrackUnavailable }
            if CMTimeCompare(destinationRange.end, cursor) > 0 { cursor = destinationRange.end }
            await progress?(.init(stage: "composing", completedUnitCount: clipIndex + 1, totalUnitCount: clips.count))
        }
        guard insertedCount > 0 else { throw HanlinAppleMediaError.nativeCompositionUnavailable }
        let populatedDuration = try await composition.load(.duration)
        if CMTimeCompare(cursor, populatedDuration) > 0 {
            composition.insertEmptyTimeRange(CMTimeRange(start: populatedDuration, duration: CMTimeSubtract(cursor, populatedDuration)))
        }
        var plan = NativeExportPlan(asset: composition, metadataSource: assets[clips[0].inputIndex])
        if !audioParameters.isEmpty {
            guard presetName != AVAssetExportPresetPassthrough else {
                throw HanlinMediaRequest.invalid("native_passthrough_ignores_audio_mix")
            }
            guard request.audioTrackGroupHandling != .preserveAlternateTracks else {
                throw HanlinMediaRequest.invalid("native_alternate_audio_handling_conflicts_with_mix")
            }
            let mix = AVMutableAudioMix(); mix.inputParameters = audioParameters
            plan.audioMix = mix
        }
        if containsVideo {
            if presetName == AVAssetExportPresetPassthrough {
                guard request.renderSize == nil, request.frameDuration == nil else {
                    throw HanlinMediaRequest.invalid("native_passthrough_ignores_video_composition")
                }
                plan.warnings.append("Native passthrough preserves composition tracks and their transforms; it does not render those tracks into a single composited picture.")
            } else {
                var configuration = try await AVVideoComposition.Configuration(for: composition)
                if let size = request.renderSize { configuration.renderSize = CGSize(width: size.width, height: size.height) }
                if let frameDuration = request.frameDuration { configuration.frameDuration = try nativeTime(frameDuration) }
                try requireNumericPositive(configuration.frameDuration)
                guard configuration.renderSize.width.isFinite, configuration.renderSize.height.isFinite,
                      configuration.renderSize.width > 0, configuration.renderSize.height > 0 else {
                    throw HanlinAppleMediaError.nativeCompositionUnavailable
                }
                plan.videoComposition = AVVideoComposition(configuration: configuration)
            }
        } else if request.renderSize != nil || request.frameDuration != nil {
            throw HanlinMediaRequest.invalid("render_options_require_video")
        }
        return plan
    }

    static func nativeAudioTimePitch(_ value: HanlinMediaAudioTimePitch) -> AVAudioTimePitchAlgorithm {
        switch value { case .spectral: .spectral; case .timeDomain: .timeDomain; case .varispeed: .varispeed }
    }
}
#endif
