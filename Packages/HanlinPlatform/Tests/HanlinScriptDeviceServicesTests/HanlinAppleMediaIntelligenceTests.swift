import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(MediaIntelligence) && canImport(AVFoundation)
import MediaIntelligence
@preconcurrency import AVFoundation
import CoreVideo
#endif

@Suite(.serialized)
struct HanlinAppleMediaIntelligenceTests {
    @Test(arguments: [
        #"{"operation":"unknown"}"#,
        #"{"operation":"capabilities","videoBase64":"AA=="}"#,
        #"{"operation":"capabilities","sourceIdentifier":"asset"}"#,
        #"{"operation":"key_frame","videoBase64":"AA=="}"#,
        #"{"operation":"key_frame","sourceIdentifier":"","videoBase64":"AA=="}"#,
        #"{"operation":"key_frame","sourceIdentifier":"asset","videoBase64":""}"#,
        #"{"operation":"key_frame","sourceIdentifier":"asset","videoBase64":"?"}"#,
        #"{"operation":"highlights","sourceIdentifier":"asset"}"#,
        #"{"operation":"highlights","sourceIdentifier":"asset","videoBase64":null}"#,
        #"{"operation":"highlights","sourceIdentifier":"asset","videoBase64":"AA==","url":"file:///private"}"#
    ])
    func invalidRequestsFailBeforeNativeAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinMediaIntelligenceRequest.decode(json) }
    }

    @Test
    func exactlyOneAuthorizedSourceIsRequired() throws {
        var request = HanlinMediaIntelligenceRequest(operation: .keyFrame)
        request.sourceIdentifier = "resource-1"
        try request.validate(externalVideoProvided: true)
        request.videoBase64 = "AA=="
        #expect(throws: (any Error).self) { try request.validate(externalVideoProvided: true) }
        #expect(throws: (any Error).self) { try HanlinMediaIntelligenceRequest(operation: .capabilities).validate(externalVideoProvided: true) }
    }

    @Test
    func passiveNativeDiscoveryAndCatalogDoNotClaimModelsOrHostExposure() async throws {
        let response = try await HanlinAppleMediaIntelligenceService().execute(.init(operation: .capabilities))
        let capabilities = try #require(response.capabilities)
        #expect(capabilities.modelReadiness == "notExposedByNativeAPI")
        #expect(response.sourceIdentifier == nil && response.keyFrame == nil && response.highlights == nil)
        let entries = HanlinAppleCapabilityCatalog.mediaIntelligenceOperations
        #expect(entries.count == HanlinMediaIntelligenceOperation.allCases.count)
        for operation in HanlinMediaIntelligenceOperation.allCases {
            let descriptor = try #require(entries.first { $0.operationID == "media_intelligence." + operation.rawValue })
            let properties = try #require(try descriptor.requestSchemaObject()["properties"] as? [String: Any])
            #expect(Set(properties.keys) == HanlinMediaIntelligenceRequest(operation: operation).requestKeys)
            #expect(!descriptor.mayRequestSystemPermission && descriptor.requiredEntitlements.isEmpty)
            #expect(descriptor.exposure["builtinTool"] == "notExposed")
        }
    }

    @Test
    func cancellationPreventsResourceAndNativeAnalyzerAccess() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var request = HanlinMediaIntelligenceRequest(operation: .keyFrame); request.sourceIdentifier = "cancelled"
            return try await HanlinAppleMediaIntelligenceService().execute(request,
                input: .fileURL(URL(fileURLWithPath: "/unavailable-video-fixture")))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(MediaIntelligence) && canImport(AVFoundation)
    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func realNativeKeyFrameRetainsAuthorizedSourceAndOriginalBytes() async throws {
        let file = try await makeVideoFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = try Data(contentsOf: file)
        var request = HanlinMediaIntelligenceRequest(operation: .keyFrame); request.sourceIdentifier = "וידאו-מקורי"
        let service = HanlinAppleMediaIntelligenceService()
        let result = try await service.execute(request, input: .fileURL(file))
        #expect(result.sourceIdentifier == request.sourceIdentifier)
        let time = try #require(result.keyFrame)
        let seconds = try #require(time.seconds)
        #expect(seconds >= 0 && seconds <= 4.001)
        #expect(result.sourceDuration?.seconds == 4)
        #expect(time.kind == "numeric" && Int64(time.value) != nil)
        #expect(try Data(contentsOf: file) == bytes)
        request.videoBase64 = bytes.base64EncodedString()
        let inline = try await service.execute(request)
        #expect(inline.sourceIdentifier == result.sourceIdentifier)
        let inlineTime = try #require(inline.keyFrame?.seconds)
        #expect(inlineTime >= 0 && inlineTime <= 4.001)
        let json = try JSONEncoder().encode(result)
        #expect(try JSONDecoder().decode(HanlinMediaIntelligenceResult.self, from: json).keyFrame == time)
        print("HANLIN_MEDIA_INTELLIGENCE_NATIVE keyframe_seconds=\(seconds) source_duration=4 original_bytes=\(bytes.count)")
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func realNativeHighlightsRetainNativeRangesAndLevels() async throws {
        let file = try await makeVideoFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let original = try Data(contentsOf: file)
        var request = HanlinMediaIntelligenceRequest(operation: .highlights); request.sourceIdentifier = "highlight-source"
        let result = try await HanlinAppleMediaIntelligenceService().execute(request, input: .fileURL(file))
        let highlights = try #require(result.highlights)
        let levels = try #require(result.levels)
        #expect(result.sourceIdentifier == "highlight-source")
        for range in highlights + levels.map(\.timeRange) {
            let start = try #require(range.start.seconds)
            let duration = try #require(range.duration.seconds)
            #expect(start >= 0 && duration >= 0 && start + duration <= 4.1)
        }
        for level in levels {
            let native = try #require(Float(level.nativeLevel))
            if native.isFinite { #expect(level.finiteLevel == Double(native)) }
            else { #expect(level.finiteLevel == nil) }
        }
        #expect(try Data(contentsOf: file) == original)
        let encoded = try JSONEncoder().encode(result)
        #expect(try JSONDecoder().decode(HanlinMediaIntelligenceResult.self, from: encoded).levels == levels)
        print("HANLIN_MEDIA_INTELLIGENCE_NATIVE highlight_ranges=\(highlights.count) native_levels=\(levels.count)")
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func nativeReferenceMovieIsRejectedBeforeURLOnlyAnalysis() async throws {
        let file = try await makeVideoFixture()
        let reference = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-reference-" + UUID().uuidString + ".mov")
        defer {
            try? FileManager.default.removeItem(at: reference)
            try? FileManager.default.removeItem(at: file)
        }
        let movie = try AVMutableMovie(settingsFrom: nil, options: nil)
        try movie.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 4, timescale: 1)),
                                  of: AVURLAsset(url: file), at: .zero, copySampleData: false)
        try movie.writeHeader(to: reference, fileType: .mov, options: .truncateDestinationToMovieHeaderOnly)
        let nativeTracks = try await AVURLAsset(url: reference).load(.tracks)
        let nativeVideo = try #require(nativeTracks.first { $0.mediaType == .video })
        #expect(try await nativeVideo.load(.isSelfContained) == false)
        let bytes = try Data(contentsOf: reference)
        var request = HanlinMediaIntelligenceRequest(operation: .keyFrame); request.sourceIdentifier = "reference-movie"
        do {
            _ = try await HanlinAppleMediaIntelligenceService().execute(request, input: .fileURL(reference))
            Issue.record("A real reference movie must not reach the URL-only native analyzer")
        } catch HanlinAppleMediaIntelligenceError.externalMediaReferenceUnsupported {
            // The original host admitted the movie header, not its referenced media.
        }
        #expect(try Data(contentsOf: reference) == bytes)
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func invalidNativeMediaNeverBecomesAnInventedTimestamp() async {
        var request = HanlinMediaIntelligenceRequest(operation: .keyFrame)
        request.sourceIdentifier = "invalid"; request.videoBase64 = Data("not native media".utf8).base64EncodedString()
        await #expect(throws: (any Error).self) { try await HanlinAppleMediaIntelligenceService().execute(request) }
    }

    @MainActor
    private func makeVideoFixture() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-intelligence-fixture-" + UUID().uuidString + ".mov")
        let settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240]
        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw FixtureError.unsupportedVideo }
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            let attributes = CVPixelBufferCreationAttributes(pixelFormatType: .init(rawValue: kCVPixelFormatType_32BGRA),
                                                            size: .init(width: 320, height: 240))
            let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: attributes)
            try writer.start(); writer.startSession(atSourceTime: .zero)
            defer { if writer.status != .completed { writer.cancelWriting() } }
            for frame in 0..<48 {
                try Task.checkCancellation()
                let buffer = try CVMutablePixelBuffer(attributes)
                try buffer.withUnsafeBuffer { native in
                    guard CVPixelBufferLockBaseAddress(native, []) == kCVReturnSuccess else { throw FixtureError.pixelBuffer }
                    defer { CVPixelBufferUnlockBaseAddress(native, []) }
                    guard let base = CVPixelBufferGetBaseAddress(native) else { throw FixtureError.pixelBuffer }
                    let stride = CVPixelBufferGetBytesPerRow(native), pixels = base.assumingMemoryBound(to: UInt8.self)
                    for y in 0..<240 {
                        for x in 0..<320 {
                            let i = y * stride + x * 4, moving = abs(x - frame * 6) < 40 && abs(y - 120) < 50
                            pixels[i] = moving ? 255 : UInt8((frame / 12) * 60)
                            pixels[i + 1] = moving ? 220 : UInt8(y % 128)
                            pixels[i + 2] = moving ? 255 : UInt8(x % 128)
                            pixels[i + 3] = 255
                        }
                    }
                }
                try await receiver.append(CVReadOnlyPixelBuffer(buffer), with: CMTime(value: Int64(frame), timescale: 12))
            }
            writer.endSession(atSourceTime: CMTime(value: 4, timescale: 1)); receiver.finish(); await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? FixtureError.unsupportedVideo }
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
    private enum FixtureError: Error { case unsupportedVideo, pixelBuffer }
    #endif
}
