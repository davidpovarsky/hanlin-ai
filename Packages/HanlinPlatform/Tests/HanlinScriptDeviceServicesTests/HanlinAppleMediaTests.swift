import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(AVFoundation) && canImport(CoreVideo) && canImport(ImageIO) && canImport(Darwin)
@preconcurrency import AVFoundation
import AVFAudio
import CoreMedia
import CoreVideo
import CoreGraphics
import ImageIO
import CryptoKit
import Darwin
#endif

@Suite("Apple media contracts and actual native files")
struct HanlinAppleMediaTests {
    @Test(arguments: [
        #"{"operation":"inspect_asset","inputBase64":null}"#,
        #"{"operation":"inspect_asset","url":"file:///not-a-grant"}"#,
        #"{"operation":"inspect_asset","preciseTiming":null}"#,
        #"{"operation":"list_tracks","trackIDs":[1,1]}"#,
        #"{"operation":"list_tracks","mediaTypes":[""]}"#,
        #"{"operation":"extract_frames","times":[]}"#,
        #"{"operation":"extract_frames","times":[{"seconds":null}]}"#,
        #"{"operation":"extract_frames","times":[{"seconds":0,"value":"0","timescale":1}]}"#,
        #"{"operation":"extract_frames","times":[{"value":"01","timescale":1}]}"#,
        #"{"operation":"extract_frames","times":[{"value":"1","timescale":0}]}"#,
        #"{"operation":"extract_frames","times":[{"value":"9223372036854775808","timescale":1}]}"#,
        #"{"operation":"extract_frames","times":[{"seconds":-1}]}"#,
        #"{"operation":"extract_frames","times":[{"seconds":0}],"maximumSize":{"width":0,"height":1}}"#,
        #"{"operation":"extract_frames","times":[{"seconds":0}],"imageQuality":0.5}"#,
        #"{"operation":"export_asset","timeRange":{"start":{"seconds":0},"duration":{"seconds":0}}}"#,
        #"{"operation":"export_asset","fileLengthLimitBytes":"-1"}"#,
        #"{"operation":"export_asset","progressIntervalSeconds":0}"#,
        #"{"operation":"export_asset","metadataPolicy":"replace"}"#,
        #"{"operation":"export_asset","metadata":[{"identifier":"mdta/title","stringValue":"x"}]}"#,
        #"{"operation":"export_asset","metadataPolicy":"replace","metadata":[{"identifier":"invalid","stringValue":"x"}]}"#,
        #"{"operation":"export_asset","metadataPolicy":"replace","metadata":[{"identifier":"mdta/title","stringValue":"x","numberValue":1}]}"#,
        #"{"operation":"export_asset","metadataPolicy":"replace","metadata":[{"identifier":"mdta/title","dateValue":"yesterday"}]}"#,
        #"{"operation":"compose","clips":[]}"#,
        #"{"operation":"compose","clips":[{"inputIndex":1}]}"#,
        #"{"operation":"compose","clips":[{"inputIndex":0,"volume":2}]}"#,
        #"{"operation":"compose","clips":[{"inputIndex":0,"targetStart":null}]}"#,
        #"{"operation":"compose","clips":[{"inputIndex":0,"volume":0.5}],"audioTrackGroupHandling":"preserveAlternateTracks"}"#
    ])
    func malformedRequestsFailBeforeNativeInputAccess(json: String) {
        #expect(throws: (any Error).self) { try HanlinMediaRequest.decode(json, externalInputCount: 1) }
    }

    @Test
    func noArtificialCountLimitAndExactTimeTransport() throws {
        var request = HanlinMediaRequest(operation: .extractFrames)
        request.times = Array(repeating: HanlinMediaTimeInput(value: 9_007_199_254_740_993, timescale: 30_000), count: 513)
        try request.validate(externalInputCount: 1)
        let data = try JSONEncoder().encode(request)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let times = try #require(object?["times"] as? [[String: Any]])
        #expect(times.count == 513)
        #expect(times.first?["value"] as? String == "9007199254740993")
        let decoded = try HanlinMediaRequest.decode(String(decoding: data, as: UTF8.self), externalInputCount: 1)
        #expect(decoded.times?.first?.value == "9007199254740993")
        #expect(decoded.effectiveOutputMode == .file)
        var compose = HanlinMediaRequest(operation: .compose)
        compose.clips = Array(repeating: .init(inputIndex: 0), count: 257)
        try compose.validate(externalInputCount: 1)
    }

    @Test
    func schemasMatchActualRequestKeysAndExposeFileReceipts() throws {
        for operation in HanlinMediaOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "media." + operation.rawValue))
            let objectValue = try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8))
            let schema = try #require(objectValue as? [String: Any])
            let fields = try #require(schema["properties"] as? [String: Any])
            #expect(Set(fields.keys) == operation.requestKeys)
            #expect(fields["url"] == nil && fields["outputURL"] == nil && fields["frameOutputURLs"] == nil)
            if operation == .extractFrames || operation.writesOutput {
                let mode = try #require(fields["outputMode"] as? [String: Any])
                #expect(mode["default"] as? String == "file")
            }
            #expect(descriptor.errorSemantics.contains { $0.contains("cancelled") })
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(declarations.contains("HanlinMediaExportReceipt"))
        #expect(declarations.contains("HanlinMediaFrame"))
        #expect(declarations.contains("HanlinMediaTimeInput"))
        #expect(!declarations.contains("export type HanlinMediaMetadataInput = unknown"))
    }

    #if canImport(AVFoundation) && canImport(CoreVideo) && canImport(ImageIO) && canImport(Darwin)
    @Test @MainActor
    func actualNativeAssetTracksMetadataAndCompatibility() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.mov")
        try await Self.video(source)
        let inputBytes = try Data(contentsOf: source)
        let service = HanlinAppleMediaService()
        async let fileResult = service.execute(.init(operation: .inspectAsset), inputs: [.fileURL(source)])
        async let dataResult = service.execute(.init(operation: .inspectAsset), inputs: [.data(inputBytes)])
        let (file, data) = try await (fileResult, dataResult)
        #expect(file.asset?.duration == data.asset?.duration)
        #expect(file.asset?.duration.seconds == 2)
        #expect(file.asset?.trackCount == 1)
        let tracks = try await service.execute(.init(operation: .listTracks), inputs: [.fileURL(source)])
        let track = try #require(tracks.tracks.first)
        #expect(track.mediaType == AVMediaType.video.rawValue)
        #expect(track.naturalSize == .init(width: 64, height: 48))
        #expect(track.preferredTransform == .init(a: 0, b: 1, c: -1, d: 0, tx: 48, ty: 0))
        #expect(track.formats.first?.videoWidth == 64)
        var metadata = HanlinMediaRequest(operation: .readMetadata)
        metadata.metadataIdentifiers = [AVMetadataIdentifier.quickTimeMetadataTitle.rawValue]
        let values = try await service.execute(metadata, inputs: [.data(inputBytes)])
        #expect(values.metadata.contains { $0.stringValue == "Hanlin native fixture" })
        var capabilities = HanlinMediaRequest(operation: .exportCapabilities)
        capabilities.presetName = AVAssetExportPresetPassthrough
        let compatible = try await service.execute(capabilities, inputs: [.fileURL(source)])
        #expect(compatible.exportCapabilities.count == 1)
        #expect(compatible.exportCapabilities[0].fileTypes.contains(AVFileType.mov.rawValue))
        #expect(try Data(contentsOf: source) == inputBytes)
    }

    @Test @MainActor
    func suppliedWAVEKeepsAudioFormatThroughFileAndInlineInspection() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.wav")
        try Self.audio(source)
        let bytes = try Data(contentsOf: source)
        let opaque = directory.appendingPathComponent("authorized-input")
        try FileManager.default.moveItem(at: source, to: opaque)
        let service = HanlinAppleMediaService()
        let file = try await service.execute(.init(operation: .listTracks), inputs: [.fileURL(opaque)])
        var request = HanlinMediaRequest(operation: .listTracks)
        request.inputBase64 = [bytes.base64EncodedString()]
        let inline = try await service.execute(request)
        for result in [file, inline] {
            let track = try #require(result.tracks.first)
            #expect(result.tracks.count == 1 && track.mediaType == AVMediaType.audio.rawValue)
            #expect(track.timeRange.duration.seconds == 2)
            #expect(track.formats.first?.audioSampleRate == 48_000)
            #expect(track.formats.first?.audioChannels == 1)
        }
        #expect(try Data(contentsOf: opaque) == bytes)
    }

    @Test @MainActor
    func actualNativeFramesHaveOrderedReceiptsRealPixelsAndFailures() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.mov")
        try await Self.video(source)
        var request = HanlinMediaRequest(operation: .extractFrames)
        request.times = [.init(value: 0, timescale: 2), .init(value: 2, timescale: 2), .init(seconds: 99)]
        request.toleranceBefore = .init(seconds: 0); request.toleranceAfter = .init(seconds: 0)
        request.maximumSize = .init(width: 24, height: 32)
        let urls = (0..<3).map { directory.appendingPathComponent("frame-\($0).png") }
        let observed = MediaProgressValues()
        let result = try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(source)], frameOutputURLs: urls) {
            await observed.append($0)
        }
        #expect(result.completionStatus == "partial")
        #expect(result.frames.map(\.requestIndex) == [0, 1, 2])
        #expect(result.frames[0].committed && result.frames[1].committed && !result.frames[2].committed)
        #expect(result.frames.allSatisfy { $0.data == nil })
        #expect(result.frames[2].failure != nil)
        #expect(!FileManager.default.fileExists(atPath: urls[2].path))
        for index in 0..<2 {
            let bytes = try Data(contentsOf: urls[index])
            #expect(result.frames[index].byteCount == String(bytes.count))
            #expect(result.frames[index].sha256 == Self.sha(bytes))
            #expect(result.frames[index].width == 24 && result.frames[index].height == 32)
            let color = try Self.centerColor(bytes)
            #expect(index == 0 ? color.red > color.blue + 120 : color.blue > color.red + 120)
        }
        let events = await observed.values
        #expect(events.filter { $0.stage == "frame" }.count == 3)
        #expect(events.allSatisfy { $0.frame?.data == nil })
    }

    @Test @MainActor
    func actualNativeAudioTrimAndMetadataReplacementCommitOneFile() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.caf")
        try Self.audio(source)
        let original = try Data(contentsOf: source)
        var request = HanlinMediaRequest(operation: .extractAudio)
        request.timeRange = .init(start: .init(value: 1, timescale: 2), duration: .init(value: 1, timescale: 2))
        request.metadataPolicy = .replace
        request.metadata = [.init(identifier: AVMetadataIdentifier.commonIdentifierTitle.rawValue, stringValue: "Trimmed Hanlin")]
        let output = directory.appendingPathComponent("trimmed.m4a")
        let result = try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(source)], outputURL: output)
        let receipt = try #require(result.export)
        let encoded = try Data(contentsOf: output)
        #expect(receipt.committed && receipt.outputMode == .file && receipt.data == nil)
        #expect(receipt.sha256 == Self.sha(encoded))
        #expect(receipt.byteCount == String(encoded.count))
        let native = AVURLAsset(url: output, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let actualDuration = try await native.load(.duration)
        #expect(receipt.duration.seconds == actualDuration.seconds)
        // One AAC-LC packet is 1024 source samples. Verify real trimming to the
        // requested half second, within native packet quantization.
        #expect(abs(actualDuration.seconds - 0.5) <= 1024.0 / 48_000.0)
        let tracks = try await native.load(.tracks)
        #expect(!tracks.isEmpty && tracks.allSatisfy { $0.mediaType == .audio })
        let titles = try await native.load(.commonMetadata)
        let title = try #require(titles.first { $0.commonKey == .commonKeyTitle })
        let titleValue = try await title.load(.stringValue)
        #expect(titleValue == "Trimmed Hanlin")
        #expect(try Data(contentsOf: source) == original)
    }

    @Test @MainActor
    func actualNativeCompositionScalesTimeAndPreservesFrameOrder() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.mov")
        try await Self.video(source)
        var first = HanlinMediaCompositionClip(inputIndex: 0)
        first.sourceRange = .init(start: .init(seconds: 0), duration: .init(seconds: 1))
        first.targetDuration = .init(value: 1, timescale: 2)
        var second = HanlinMediaCompositionClip(inputIndex: 1)
        second.sourceRange = .init(start: .init(seconds: 1), duration: .init(seconds: 1))
        var request = HanlinMediaRequest(operation: .compose)
        request.clips = [first, second]
        let output = directory.appendingPathComponent("composition.mp4")
        let service = HanlinAppleMediaService()
        let result = try await service.execute(request, inputs: [.fileURL(source), .fileURL(source)], outputURL: output)
        #expect(result.export?.committed == true)
        #expect(result.export?.duration.seconds == 1.5)
        var frames = HanlinMediaRequest(operation: .extractFrames)
        frames.times = [.init(seconds: 0), .init(value: 1, timescale: 2)]
        frames.toleranceBefore = .init(seconds: 0); frames.toleranceAfter = .init(seconds: 0)
        frames.outputMode = .inline
        let resultFrames = try await service.execute(frames, inputs: [.fileURL(output)])
        #expect(resultFrames.completionStatus == "completed")
        let redData = try #require(resultFrames.frames.first?.data)
        let blueData = try #require(resultFrames.frames.last?.data)
        let red = try Self.centerColor(redData), blue = try Self.centerColor(blueData)
        #expect(red.red > red.blue + 120)
        #expect(blue.blue > blue.red + 120)
    }

    @Test @MainActor
    func actualNativeCancelBeforeCommitAndLateCommitAcknowledgment() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.caf")
        try Self.audio(source)
        let service = HanlinAppleMediaService()
        let request = HanlinMediaRequest(operation: .exportAsset)
        let before = directory.appendingPathComponent("cancel-before.m4a")
        let cancelled = Task {
            try await service.execute(request, inputs: [.fileURL(source)], outputURL: before) { event in
                if event.stage == "committing" { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do { _ = try await cancelled.value; Issue.record("Cancellation before publication must throw") }
        catch is CancellationError {}
        #expect(!FileManager.default.fileExists(atPath: before.path))
        let after = directory.appendingPathComponent("cancel-after.m4a")
        let committed = Task {
            try await service.execute(request, inputs: [.fileURL(source)], outputURL: after) { event in
                if event.stage == "completed" { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let actual = try await committed.value
        #expect(actual.export?.committed == true)
        #expect(FileManager.default.fileExists(atPath: after.path))
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(!names.contains { $0.hasPrefix(".hanlin-apple-output-") })
    }

    @Test @MainActor
    func actualNativeFrameCancellationRetainsOnlyPublishedReceipts() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.mov")
        try await Self.video(source)
        var configuration = HanlinMediaRequest(operation: .extractFrames)
        configuration.times = [.init(seconds: 0), .init(value: 1, timescale: 2), .init(seconds: 1)]
        let request = configuration
        let urls = (0..<3).map { directory.appendingPathComponent("cancel-frame-\($0).png") }
        let task = Task {
            try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(source)], frameOutputURLs: urls) { event in
                if event.stage == "frame" { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let result = try await task.value
        #expect(result.completionStatus == "cancelled" && result.cancelled)
        #expect(result.frames.count == 1 && result.frames[0].requestIndex == 0)
        #expect(result.frames[0].committed && result.frames[0].data == nil)
        #expect(FileManager.default.fileExists(atPath: urls[0].path))
        #expect(!FileManager.default.fileExists(atPath: urls[1].path))
        #expect(!FileManager.default.fileExists(atPath: urls[2].path))
    }

    @Test @MainActor
    func concurrentNativeExportsNeverOverwriteTheWinningDestination() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.caf")
        try Self.audio(source)
        let output = directory.appendingPathComponent("race.m4a")
        let service = HanlinAppleMediaService(), request = HanlinMediaRequest(operation: .exportAsset)
        let first = Task { try await service.execute(request, inputs: [.fileURL(source)], outputURL: output) }
        let second = Task { try await service.execute(request, inputs: [.fileURL(source)], outputURL: output) }
        let outcomes = await [first.result, second.result]
        var receipts: [HanlinMediaExportReceipt] = []
        var failures: [any Error] = []
        for outcome in outcomes {
            switch outcome {
            case .success(let result): receipts.append(try #require(result.export))
            case .failure(let error): failures.append(error)
            }
        }
        #expect(receipts.count == 1 && failures.count == 1)
        let winner = try #require(receipts.first)
        #expect(winner.sha256 == Self.sha(try Data(contentsOf: output)))
        let error = try #require(failures.first) as NSError
        #expect((error.domain == NSCocoaErrorDomain && error.code == CocoaError.Code.fileWriteFileExists.rawValue) ||
                (error.domain == NSPOSIXErrorDomain && error.code == Int(EEXIST)))
    }

    private actor MediaProgressValues {
        var values: [HanlinMediaProgress] = []
        func append(_ value: HanlinMediaProgress) { values.append(value) }
    }
    private static func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinNativeMediaTest-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }
    private static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    @MainActor
    private static func audio(_ url: URL) throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 96_000))
        buffer.frameLength = 96_000
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<96_000 { samples[index] = Float(sin(Double(index) * 2 * .pi * 440 / 48_000) * 0.2) }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }

    @MainActor
    private static func video(_ url: URL) async throws {
        let settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 48]
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw FixtureFailure.native("H264 fixture format unsupported") }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.transform = .init(a: 0, b: 1, c: -1, d: 0, tx: 48, ty: 0)
        let attributes = CVPixelBufferCreationAttributes(pixelFormatType: .init(rawValue: kCVPixelFormatType_32BGRA),
                                                        size: .init(width: 64, height: 48))
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: attributes)
        let title = AVMutableMetadataItem()
        title.identifier = .quickTimeMetadataTitle; title.value = "Hanlin native fixture" as NSString
        writer.metadata = [title]
        try writer.start(); writer.startSession(atSourceTime: .zero)
        defer { if writer.status != .completed { writer.cancelWriting() } }
        for frame in 0..<4 {
            try Task.checkCancellation()
            let buffer = try CVMutablePixelBuffer(attributes)
            try buffer.withUnsafeBuffer { native in
                guard CVPixelBufferLockBaseAddress(native, []) == kCVReturnSuccess else { throw FixtureFailure.native("pixel lock") }
                defer { CVPixelBufferUnlockBaseAddress(native, []) }
                guard let base = CVPixelBufferGetBaseAddress(native) else { throw FixtureFailure.native("pixel bytes") }
                let stride = CVPixelBufferGetBytesPerRow(native), bytes = base.assumingMemoryBound(to: UInt8.self)
                for y in 0..<48 {
                    for x in 0..<64 {
                        let offset = y * stride + x * 4
                        bytes[offset] = frame < 2 ? 0 : 255
                        bytes[offset + 1] = 0
                        bytes[offset + 2] = frame < 2 ? 255 : 0
                        bytes[offset + 3] = 255
                    }
                }
            }
            try await receiver.append(CVReadOnlyPixelBuffer(buffer), with: CMTime(value: Int64(frame), timescale: 2))
        }
        writer.endSession(atSourceTime: CMTime(value: 4, timescale: 2))
        receiver.finish()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? FixtureFailure.native("writer completion") }
    }
    private enum FixtureFailure: Error { case native(String) }

    private static func centerColor(_ data: Data) throws -> (red: Int, blue: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var bytes = [UInt8](repeating: 0, count: 4)
        try bytes.withUnsafeMutableBytes { storage in
            let context = try #require(CGContext(data: storage.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                                 bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.interpolationQuality = .none
            context.translateBy(x: 0.5 - CGFloat(image.width) / 2, y: 0.5 - CGFloat(image.height) / 2)
            context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(image.width), height: CGFloat(image.height)))
        }
        return (Int(bytes[0]), Int(bytes[2]))
    }
    #endif
}
