import Foundation
#if canImport(MediaIntelligence) && canImport(AVFoundation)
import MediaIntelligence
@preconcurrency import AVFoundation
import UniformTypeIdentifiers
#endif

/// One original public VideoAnalyzer service. This layer admits the existing
/// authorized snapshot, never a caller-selected path or a remote media URL.
public struct HanlinAppleMediaIntelligenceService: Sendable {
    public init() {}

    @concurrent
    public func execute(_ request: HanlinMediaIntelligenceRequest,
                        input: HanlinAppleResourceInput? = nil) async throws -> HanlinMediaIntelligenceResult {
        try Task.checkCancellation()
        try request.validate(externalVideoProvided: input != nil)
        var result = HanlinMediaIntelligenceResult(operation: request.operation)
        if request.operation == .capabilities {
            result.capabilities = Self.capabilities
            return result
        }
        #if canImport(MediaIntelligence) && canImport(AVFoundation)
        if #available(macOS 27.0, iOS 27.0, *) {
            let original: HanlinAppleResourceInput
            if let input { original = input }
            else if let bytes = request.videoBase64 { original = .data(try HanlinMediaIntelligenceRequest.bytes(bytes)) }
            else { throw HanlinMediaIntelligenceRequest.invalid("video_required") }
            let snapshot = try HanlinAppleResourceAccess.fileSnapshot(original, checkCancellation: { try Task.checkCancellation() })
            defer { snapshot.cleanup() }
            guard case .fileURL(let sourceURL) = snapshot.input,
                  let identifier = request.sourceIdentifier else { throw HanlinMediaIntelligenceRequest.invalid("authorized_video_and_identifier_required") }
            let mimeType = try HanlinAppleMediaService.snapshotMIMEType(sourceURL, original: original)
            let asset = HanlinAppleMediaService.nativeAsset(url: sourceURL, preciseTiming: true, mimeType: mimeType)
            if try await asset.load(.hasProtectedContent) { throw HanlinAppleMediaIntelligenceError.protectedContent }
            let tracks = try await asset.load(.tracks)
            guard tracks.contains(where: { $0.mediaType == .video }) else { throw HanlinAppleMediaIntelligenceError.noVideoTrack }
            // VideoAnalyzer accepts only URLs and cannot receive our restricted
            // AVURLAsset. Reject every external track before that URL-only call.
            for track in tracks {
                try Task.checkCancellation()
                guard try await track.load(.isSelfContained) else {
                    throw HanlinAppleMediaIntelligenceError.externalMediaReferenceUnsupported
                }
            }
            let duration = try await asset.load(.duration)
            try Task.checkCancellation()

            // Opaque coordinated snapshot names lack the container hint required
            // by some Apple URL-only consumers. A private per-call copy retains
            // the original bytes and only the detected native MIME extension.
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-media-intelligence-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: directory) }
            var url = directory.appendingPathComponent("authorized-video")
            if let mimeType, let ext = UTType(mimeType: mimeType)?.preferredFilenameExtension { url.appendPathExtension(ext) }
            try FileManager.default.copyItem(at: sourceURL, to: url)
            try Task.checkCancellation()
            // A caller's display/source identifier is not a content-version key.
            // Give the native snapshot a distinct identity to prevent a shared
            // analyzer from reusing another revision under the same caller ID.
            let native = MediaIntelligenceVideoAsset(id: .init(UUID().uuidString), kind: .url(url))
            result.sourceIdentifier = identifier
            result.sourceDuration = HanlinAppleMediaService.time(duration)
            switch request.operation {
            case .keyFrame:
                let response = try await VideoAnalyzer.shared.analyze(native, for: KeyFrameAnalysisRequest())
                try Task.checkCancellation()
                result.keyFrame = HanlinAppleMediaService.time(try response.get().timestamp)
            case .highlights:
                let response = try await VideoAnalyzer.shared.analyze(native, for: HighlightAnalysisRequest())
                try Task.checkCancellation()
                let values = try response.get()
                result.highlights = values.highlights.map(HanlinAppleMediaService.range)
                result.levels = values.levels.map {
                    .init(timeRange: HanlinAppleMediaService.range($0.timeRange), nativeLevel: String($0.level),
                          finiteLevel: $0.level.isFinite ? Double($0.level) : nil)
                }
            case .capabilities: break
            }
            // The public VideoAnalyzer has no cancel method. The snapshot and
            // typed copy stay alive until its async operation actually returns.
            try Task.checkCancellation()
            return result
        }
        #endif
        throw HanlinAppleMediaIntelligenceError.frameworkUnavailable
    }

    static var capabilities: HanlinMediaIntelligenceCapabilities {
        #if canImport(MediaIntelligence) && canImport(AVFoundation)
        if #available(macOS 27.0, iOS 27.0, *) {
            return .init(apiAvailable: true, declaredVideoAnalyses: ["key_frame", "highlights"], minimumOSVersion: "27.0",
                         modelReadiness: "notExposedByNativeAPI", unavailableReason: nil)
        }
        #endif
        return .init(apiAvailable: false, declaredVideoAnalyses: [], minimumOSVersion: "27.0",
            modelReadiness: "notExposedByNativeAPI", unavailableReason: "MediaIntelligence_requires_OS_27_and_the_public_framework")
    }
}
