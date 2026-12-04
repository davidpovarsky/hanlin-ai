import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(CoreMedia) && canImport(CoreImage) && canImport(ImageIO) && canImport(Darwin)
import CoreMedia
import CoreVideo
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import AVFoundation
import CryptoKit
#endif

@Suite("Native screen frame ownership and closed capture contracts", .serialized)
struct HanlinAppleScreenCaptureTests {
    @Test
    func recordingFingerprintIsBackwardCompatibleAndInTheClosedSchema() throws {
        let old = #"{"fileURL":"file:///original.mov","typeIdentifier":"com.apple.quicktime-movie","byteCount":24,"durationSeconds":1}"#
        var receipt = try JSONDecoder().decode(HanlinScreenCaptureRecording.self, from: Data(old.utf8))
        #expect(receipt.sha256 == nil)
        receipt.sha256 = String(repeating: "a", count: 64)
        let encoded = try JSONEncoder().encode(receipt)
        #expect(try JSONDecoder().decode(HanlinScreenCaptureRecording.self, from: encoded).sha256 == receipt.sha256)
        let definitions = HanlinAppleCapabilityCatalog.screenCaptureDefinitions
        let schema = try #require(definitions["HanlinScreenCaptureRecording"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let hash = try #require(properties["sha256"] as? [String: Any])
        #expect(hash["pattern"] as? String == "^[0-9a-f]{64}$")
        #expect(schema["additionalProperties"] as? Bool == false)
        #expect(!(schema["required"] as? [String] ?? []).contains("sha256"))
    }

    @Test(arguments: [
        #"{"operation":"request_selection"}"#,
        #"{"operation":"request_selection","source":"fullDisplay","ownerID":"model-controlled"}"#,
        #"{"operation":"request_selection","source":"fullDisplay","width":12}"#,
        #"{"operation":"request_selection","source":"fullDisplay","width":12,"height":3,"maximumPixelCount":35}"#,
        #"{"operation":"request_selection","source":"fullDisplay","maximumPixelCount":0}"#,
        #"{"operation":"request_selection","source":"fullDisplay","samplingIntervalSeconds":-1}"#,
        #"{"operation":"request_selection","source":"fullDisplay","backend":"replayKit"}"#,
        #"{"operation":"request_selection","source":"currentApplication","backend":"replayKit","capturesAudio":true}"#,
        #"{"operation":"request_selection","source":"currentApplication","backend":"replayKit","showsMicrophoneControl":true}"#,
        #"{"operation":"request_selection","source":"currentApplication","backend":"replayKit","allowsBackgroundCapture":true}"#,
        #"{"operation":"capture_frame"}"#,
        #"{"operation":"status","sessionID":null}"#,
        #"{"operation":"capture_frame","sessionID":"00000000-0000-0000-0000-000000000001","previousFrameSHA256":"ABC"}"#,
        #"{"operation":"recognize_text","sessionID":"00000000-0000-0000-0000-000000000001","recognitionLanguages":[" "]}"#,
        #"{"operation":"recognize_text","sessionID":"00000000-0000-0000-0000-000000000001","recognitionLanguages":["en-US","en-US"]}"#,
        #"{"operation":"start_recording","sessionID":"00000000-0000-0000-0000-000000000001","outputURL":"file:///unapproved.mp4"}"#,
        #"{"operation":"export_clip","sessionID":"00000000-0000-0000-0000-000000000001","durationSeconds":0}"#,
        #"{"operation":"export_clip","sessionID":"00000000-0000-0000-0000-000000000001","durationSeconds":15.1}"#,
        #"{"operation":"stop","sessionID":"00000000-0000-0000-0000-000000000001","capturesAudio":true}"#
    ])
    func invalidClientFieldsCannotAcquireCaptureOrArtifactOwnership(json: String) {
        #expect(throws: (any Error).self) { try HanlinScreenCaptureRequest.decode(json) }
    }

    @Test(arguments: HanlinScreenCaptureOperation.allCases)
    func everyOperationHasClosedCatalogContractAndHonestDeviceGate(operation: HanlinScreenCaptureOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.screenCaptureDescriptors.first { $0.operationID == "screen_capture." + operation.rawValue })
        let schema = try #require(JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(properties.keys) == operation.requestKeys)
        #expect(schema["additionalProperties"] as? Bool == false)
        #expect(properties["ownerID"] == nil && properties["outputURL"] == nil)
        #expect(descriptor.requiresForeground == (operation == .requestSelection))
        #expect(descriptor.mayRequestSystemPermission == (operation == .requestSelection))
        #expect(descriptor.verification["device"] == "NOT_RUN")
        #expect(descriptor.exposure["builtinTool"] == "notExposed")
        let response = try #require(JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        let definitions = try #require(response["$defs"] as? [String: Any])
        let refs = Self.references(response)
        #expect(refs.allSatisfy { definitions[$0] != nil })
        if operation == .recognizeText { #expect(definitions["HanlinScreenCaptureVisionResult"] != nil) }
        if operation == .captureFrame { #expect(definitions["HanlinAppleImageArtifact"] != nil) }
    }

    @Test
    func validExplicitContractsRoundTripWithoutInventingResources() throws {
        let selected = try HanlinScreenCaptureRequest.decode(#"{"operation":"request_selection","source":"fullDisplay","samplingIntervalSeconds":0,"width":640,"height":480,"maximumPixelCount":307200,"capturesAudio":true,"showsMicrophoneControl":true}"#)
        #expect(selected.source == .fullDisplay && selected.samplingIntervalSeconds == 0)
        let fallback = try HanlinScreenCaptureRequest.decode(#"{"operation":"request_selection","source":"currentApplication","backend":"replayKit"}"#)
        #expect(fallback.backend == .replayKit)
        let clip = try HanlinScreenCaptureRequest.decode(#"{"operation":"export_clip","sessionID":"00000000-0000-0000-0000-000000000001","durationSeconds":15}"#)
        #expect(clip.durationSeconds == 15)
        let bytes = try JSONEncoder().encode(selected)
        #expect(try HanlinScreenCaptureRequest.decode(String(decoding: bytes, as: UTF8.self)).width == 640)
        var invalid = HanlinScreenCaptureRequest(operation: .requestSelection)
        invalid.source = .fullDisplay; invalid.width = Int.max; invalid.height = 2
        #expect(throws: (any Error).self) { try invalid.validate() }
        invalid.width = nil; invalid.height = nil; invalid.samplingIntervalSeconds = .infinity
        #expect(throws: (any Error).self) { try invalid.validate() }
    }

    private static func references(_ value: Any) -> Set<String> {
        if let object = value as? [String: Any] {
            var result = Set<String>()
            if let ref = object["$ref"] as? String, ref.hasPrefix("#/$defs/") { result.insert(String(ref.dropFirst(8))) }
            for child in object.values { result.formUnion(references(child)) }
            return result
        }
        if let array = value as? [Any] { return array.reduce(into: Set<String>()) { $0.formUnion(references($1)) } }
        return []
    }

    #if canImport(CoreMedia) && canImport(CoreImage) && canImport(ImageIO) && canImport(Darwin)
    @Test
    func finalizedNativeMovieUsesOriginalStreamingFingerprint() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let staged = directory.appendingPathComponent("staged.mov")
        let destination = directory.appendingPathComponent("published.mov")
        let writer = try AVAssetWriter(outputURL: staged, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 48])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
            sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 48,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]])
        #expect(writer.canAdd(input)); writer.add(input)
        #expect(writer.startWriting()); writer.startSession(atSourceTime: .zero)
        var pixel: CVPixelBuffer?
        #expect(CVPixelBufferCreate(kCFAllocatorDefault, 64, 48, kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixel) == kCVReturnSuccess)
        let frame = try #require(pixel)
        CVPixelBufferLockBaseAddress(frame, [])
        let memory = try #require(CVPixelBufferGetBaseAddress(frame))
        memset(memory, 127, CVPixelBufferGetBytesPerRow(frame) * 48)
        CVPixelBufferUnlockBaseAddress(frame, [])
        for index in 0..<2 {
            let deadline = ContinuousClock.now.advanced(by: .seconds(10))
            while !input.isReadyForMoreMediaData, writer.status == .writing, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(input.isReadyForMoreMediaData)
            #expect(adaptor.append(frame, withPresentationTime: CMTime(value: Int64(index), timescale: 2)))
        }
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1)); input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        let receipt = try await HanlinAppleScreenRecordingArtifact.inspect(at: staged, destination: destination,
            typeIdentifier: AVFileType.mov.rawValue)
        let bytes = try Data(contentsOf: staged)
        let expected = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        #expect(receipt.byteCount == bytes.count && receipt.sha256 == expected)
        #expect(receipt.durationSeconds == 1)
        #expect(receipt.fileURL == destination.absoluteString)
        #expect(receipt.typeIdentifier == AVFileType.mov.rawValue && receipt.mimeType == "video/quicktime")
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        let cancelled = Task { try await HanlinAppleScreenRecordingArtifact.inspect(at: staged,
            destination: destination, typeIdentifier: AVFileType.mov.rawValue) }
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(try Data(contentsOf: staged) == bytes)
    }

    @Test
    func selectedNativeDimensionsArePreservedUnlessResizeIsExplicit() throws {
        var request = HanlinScreenCaptureRequest(operation: .requestSelection)
        request.source = .fullDisplay
        let native = try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: 13.25, nativeHeight: 7.125, scale: 2, request: request)
        #expect(native.width == 27 && native.height == 15)
        request.maximumPixelCount = 404
        #expect(throws: (any Error).self) { try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: 13.25, nativeHeight: 7.125, scale: 2, request: request) }
        request.width = 20; request.height = 10
        let explicit = try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: 1000, nativeHeight: 1000, scale: 3, request: request)
        #expect(explicit.width == 20 && explicit.height == 10)
        #expect(throws: (any Error).self) { try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: 0, nativeHeight: 1, scale: 2, request: request) }
        #expect(throws: (any Error).self) { try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: 1, nativeHeight: 1, scale: .nan, request: request) }
        request.width = nil; request.height = nil; request.maximumPixelCount = nil
        #expect(throws: (any Error).self) { try HanlinAppleScreenFrameBuffer.outputSize(nativeWidth: Double.greatestFiniteMagnitude, nativeHeight: 1, scale: 2, request: request) }
    }

    @Test @MainActor
    func capabilityInspectionDoesNotCreateAnOwnedCaptureSession() async throws {
        let service = HanlinAppleScreenCaptureService.shared
        let result = try await service.execute(.init(operation: .capabilities), ownerID: "test-capabilities")
        #expect(result.status.phase == .idle && result.status.sessionID == nil)
        let capabilities = try #require(result.capabilities)
        #if targetEnvironment(simulator)
        #expect(capabilities.simulator)
        #expect(!capabilities.screenCaptureKitCompiled && !capabilities.screenCaptureKitAvailable && !capabilities.replayKitAvailable)
        #endif
        #expect(capabilities.preferredBackend == .screenCaptureKit)
        let status = try await service.execute(.init(operation: .status), ownerID: "test-capabilities")
        #expect(status.status.sessionID == nil && status.status.frames.retainedFrames == 0)
        await #expect(throws: (any Error).self) {
            try await service.execute(.init(operation: .captureFrame, sessionID: UUID()), ownerID: "test-capabilities")
        }
    }

    @Test
    func nativeSamplingReplacesOneLatestFrameAndRetainsOnlyOneRenderLease() throws {
        let owner = UUID(), store = HanlinAppleScreenFrameBuffer()
        try store.begin(sessionID: owner, interval: 1, maximumPixelCount: 48)
        let first = try Self.sample(width: 8, height: 6)
        store.receive(first, sessionID: owner, complete: true, orientation: .up, now: 10)
        var lease: HanlinAppleScreenFrameBuffer.Lease? = try store.lease(sessionID: owner)
        #expect(store.statistics().retainedFrames == 1)
        store.receive(try Self.sample(width: 8, height: 6), sessionID: owner, complete: true, orientation: .up, now: 10.5)
        #expect(store.statistics().accepted == 1 && store.statistics().dropped == 1)
        for index in 1...100 {
            store.receive(try Self.sample(width: 8, height: 6), sessionID: owner, complete: true, orientation: .up, now: 10 + Double(index))
            #expect(store.statistics().retainedFrames <= 2)
        }
        #expect(store.statistics().accepted == 101 && store.statistics().retainedFrames == 2)
        #expect(throws: (any Error).self) { try store.lease(sessionID: owner) }
        let frame = try #require(lease).render()
        #expect(frame.sequence == 1) // The immutable render retains its own snapshot.
        lease = nil
        #expect(store.statistics().retainedFrames == 1)
        store.invalidate(sessionID: owner)
        #expect(store.statistics().retainedFrames == 0 && store.statistics().retainedBytes == 0)
    }

    @Test
    func privacyTransitionsRevokeAlreadyLeasedPixelsBeforePublication() throws {
        let id = UUID(), store = HanlinAppleScreenFrameBuffer(), buffer = try Self.sample()
        try store.begin(sessionID: id, interval: 0, maximumPixelCount: nil)
        store.receive(buffer, sessionID: id, complete: true, orientation: .up, now: 1)
        var lease: HanlinAppleScreenFrameBuffer.Lease? = try store.lease(sessionID: id)
        store.noteIdle(sessionID: id)
        #expect(throws: Never.self) { try lease?.requireActive() }
        store.receive(buffer, sessionID: id, complete: false, orientation: .up, now: 2)
        #expect(throws: (any Error).self) { try lease?.render() }
        #expect(throws: (any Error).self) { try store.lease(sessionID: id) }
        #expect(store.statistics().latestPixelWidth == nil)
        lease = nil
        #expect(store.statistics().retainedFrames == 0)
    }

    @Test
    func oldSessionCallbacksAndLeasesCannotContaminateTheNextOwner() throws {
        let first = UUID(), second = UUID(), store = HanlinAppleScreenFrameBuffer(), buffer = try Self.sample()
        try store.begin(sessionID: first, interval: 0, maximumPixelCount: nil)
        store.receive(buffer, sessionID: first, complete: true, orientation: .up, now: 1)
        var lease: HanlinAppleScreenFrameBuffer.Lease? = try store.lease(sessionID: first)
        #expect(throws: (any Error).self) { try store.begin(sessionID: second, interval: 0, maximumPixelCount: nil) }
        store.invalidate(sessionID: first)
        #expect(throws: (any Error).self) { try store.begin(sessionID: second, interval: 0, maximumPixelCount: nil) }
        #expect(throws: (any Error).self) { try lease?.render() }
        lease = nil
        try store.begin(sessionID: second, interval: 0, maximumPixelCount: nil)
        store.receive(buffer, sessionID: first, complete: true, orientation: .up, now: 2)
        store.invalidate(sessionID: first)
        #expect(store.statistics().accepted == 0 && store.statistics().retainedFrames == 0)
        store.receive(buffer, sessionID: second, complete: true, orientation: .up, now: 3)
        #expect(try store.lease(sessionID: second).render().sequence == 1)
        store.invalidate(sessionID: second)
    }

    @Test
    func oversizedAndInvalidNativeFramesNeverRemainPublishable() throws {
        let id = UUID(), store = HanlinAppleScreenFrameBuffer()
        try store.begin(sessionID: id, interval: 0, maximumPixelCount: 48)
        store.receive(try Self.sample(width: 8, height: 6), sessionID: id, complete: true, orientation: .up, now: 1)
        store.receive(try Self.sample(width: 9, height: 6), sessionID: id, complete: true, orientation: .up, now: 2)
        #expect(store.statistics().lastDropReason == "frame_exceeds_pixel_budget" && store.statistics().retainedFrames == 0)
        let invalid = try Self.sample()
        CMSampleBufferInvalidate(invalid)
        store.receive(invalid, sessionID: id, complete: true, orientation: .up, now: 3)
        #expect(store.statistics().lastDropReason == "invalid_native_frame")
        #expect(throws: (any Error).self) { try store.lease(sessionID: id) }
        store.invalidate(sessionID: id)
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8])
    func nativePNGRenderCorrectsAllEXIFOrientationsAndPreservesExactTime(orientation: Int) throws {
        let id = UUID(), store = HanlinAppleScreenFrameBuffer()
        try store.begin(sessionID: id, interval: 0, maximumPixelCount: nil)
        let time = CMTime(value: 9_007_199_254_740_993, timescale: 600)
        store.receive(try Self.sample(width: 8, height: 6, time: time), sessionID: id, complete: true,
                      orientation: try #require(CGImagePropertyOrientation(rawValue: UInt32(orientation))), now: 1)
        let frame = try store.lease(sessionID: id).render()
        #expect(frame.presentationTimeValue == "9007199254740993" && frame.presentationTimeScale == 600)
        #expect(frame.sourceOrientation == orientation)
        #expect(frame.artifact.pixelWidth == (orientation >= 5 ? 6 : 8))
        #expect(frame.artifact.pixelHeight == (orientation >= 5 ? 8 : 6))
        let encoded = try #require(frame.artifact.dataBase64)
        let data = try #require(Data(base64Encoded: encoded))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == frame.artifact.pixelWidth && decoded.height == frame.artifact.pixelHeight)
        #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        #expect(properties[kCGImagePropertyOrientation as String] as? Int == 1)
        #expect(try Self.firstPixel(decoded) == [255, 0, 0, 255])
        #expect(frame.sha256.count == 64 && frame.changedFromPrevious == nil)
        let same = try store.lease(sessionID: id).render(previousSHA256: frame.sha256)
        #expect(same.changedFromPrevious == false)
        store.invalidate(sessionID: id)
    }

    @Test
    func framePublicationUsesOriginalExclusiveResourceOutput() throws {
        let id = UUID(), store = HanlinAppleScreenFrameBuffer()
        try store.begin(sessionID: id, interval: 0, maximumPixelCount: nil)
        store.receive(try Self.sample(), sessionID: id, complete: true, orientation: .up, now: 1)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-screen-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("frame.png")
        let frame = try store.lease(sessionID: id).render(outputURL: destination, previousSHA256: String(repeating: "0", count: 64))
        #expect(frame.artifact.fileURL == destination.absoluteString && frame.artifact.dataBase64 == nil)
        #expect(frame.changedFromPrevious == true)
        let published = try Data(contentsOf: destination)
        #expect(published.count == frame.artifact.byteCount)
        #expect(throws: (any Error).self) { try store.lease(sessionID: id).render(outputURL: destination) }
        #expect(try Data(contentsOf: destination) == published)
        let revoked = directory.appendingPathComponent("revoked.png")
        let lease = try store.lease(sessionID: id)
        store.invalidate(sessionID: id)
        #expect(throws: (any Error).self) { try lease.render(outputURL: revoked) }
        #expect(!FileManager.default.fileExists(atPath: revoked.path))
    }

    @Test @MainActor
    func cancelledNativeRenderCannotPublishAFile() async throws {
        let id = UUID(), store = HanlinAppleScreenFrameBuffer()
        try store.begin(sessionID: id, interval: 0, maximumPixelCount: nil)
        store.receive(try Self.sample(), sessionID: id, complete: true, orientation: .up, now: 1)
        let lease = try store.lease(sessionID: id)
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-screen-cancel-" + UUID().uuidString + ".png")
        let task = Task { @MainActor in try lease.render(outputURL: destination) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        store.invalidate(sessionID: id)
    }

    @Test
    func concurrentNativeCallbacksKeepOneLatestFrameAndRespectRevocation() async throws {
        let id = UUID(), store = HanlinAppleScreenFrameBuffer()
        try store.begin(sessionID: id, interval: 0, maximumPixelCount: 48)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<100 {
                group.addTask {
                    let sample = try Self.sample(width: 8, height: 6)
                    store.receive(sample, sessionID: id, complete: true, orientation: .up, now: Double(index))
                }
            }
            try await group.waitForAll()
        }
        #expect(store.statistics().accepted == 100 && store.statistics().retainedFrames == 1)
        store.invalidate(sessionID: id)
        #expect(store.statistics().retainedFrames == 0 && store.statistics().retainedBytes == 0)
    }

    private static func sample(width: Int = 8, height: Int = 6, time: CMTime = .init(value: 1, timescale: 60)) throws -> CMSampleBuffer {
        var optional: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]]
        let created = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &optional)
        #expect(created == kCVReturnSuccess)
        let pixels = try #require(optional)
        CVPixelBufferLockBaseAddress(pixels, [])
        let address = try #require(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(pixels)
        for y in 0..<height { for x in 0..<width {
            let offset = y * stride + x * 4
            address[offset] = 0; address[offset + 1] = 0; address[offset + 2] = 255; address[offset + 3] = 255
        } }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        CVBufferSetAttachment(pixels, kCVImageBufferCGColorSpaceKey, try #require(CGColorSpace(name: CGColorSpace.sRGB)), .shouldPropagate)
        var format: CMVideoFormatDescription?
        #expect(CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixels, formatDescriptionOut: &format) == noErr)
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var result: CMSampleBuffer?
        #expect(CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixels,
            formatDescription: try #require(format), sampleTiming: &timing, sampleBufferOut: &result) == noErr)
        return try #require(result)
    }
    private static func firstPixel(_ image: CGImage) throws -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return Array(pixels.prefix(4))
    }
    #endif
}
