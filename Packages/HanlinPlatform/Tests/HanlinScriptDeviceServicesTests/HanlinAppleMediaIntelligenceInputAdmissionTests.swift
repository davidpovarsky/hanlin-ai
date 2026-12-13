import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(MediaIntelligence) && canImport(AVFoundation)
import MediaIntelligence
@preconcurrency import AVFoundation
import CoreVideo
import CryptoKit
#endif

@Suite("Original MediaIntelligence input byte admission", .serialized)
struct HanlinAppleMediaIntelligenceInputAdmissionTests {
    @Test(arguments: [false, true])
    func trustedPolicyIsAdmittedBeforeMalformedJSON(_ external: Bool) {
        let invalid = HanlinAppleMediaInputBudget(maximumFileInputByteCount: 0)
        expectInvalid("media_positive_input_budget_required") {
            _ = try HanlinMediaIntelligenceRequest.decode("{", externalVideoProvided: external,
                inputBudget: invalid)
        }
    }

    @Test(arguments: [false, true])
    func rawWireBoundaryPrecedesJSONAllocation(_ external: Bool) throws {
        let policy = budget(inline: 9, total: 128)
        let maximum = external ? policy.maximumRequestOverheadByteCount : try policy.maximumRequestByteCount()
        expectInvalid("media_request_byte_limit_exceeded") {
            _ = try HanlinMediaIntelligenceRequest.decode(String(repeating: "x", count: maximum + 1),
                externalVideoProvided: external, inputBudget: policy)
        }
        #expect(throws: (any Error).self) {
            try HanlinMediaIntelligenceRequest.decode(String(repeating: "x", count: maximum),
                externalVideoProvided: external, inputBudget: policy)
        }
    }

    @Test
    func rawAndTypedTextMeasureUTF8Bytes() throws {
        let policy = budget(inline: 9, total: 128)
        let maximum = try policy.maximumRequestByteCount()
        let text = String(repeating: "א", count: maximum / 2 + 1)
        #expect(text.count <= maximum && text.utf8.count > maximum)
        expectInvalid("media_request_byte_limit_exceeded") {
            _ = try HanlinMediaIntelligenceRequest.decode(text, inputBudget: policy)
        }
        var request = request()
        request.sourceIdentifier = String(repeating: "א", count: 33)
        expectInvalid("media_request_overhead_byte_limit_exceeded") {
            try request.validate(externalVideoProvided: true, inputBudget: budget(overhead: 64))
        }
    }

    @Test(arguments: ["source", "מקור", "quote\"slash\\\n"])
    func exactSerializedOverheadPreservesCorrelations(_ identifier: String) throws {
        var request = request()
        request.sourceIdentifier = identifier
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(request)
        let policy = budget(overhead: data.count)
        try request.validate(externalVideoProvided: true, inputBudget: policy)
        let decoded = try HanlinMediaIntelligenceRequest.decode(String(decoding: data, as: UTF8.self),
            externalVideoProvided: true, inputBudget: policy)
        #expect(decoded.sourceIdentifier == identifier)
        expectInvalid("media_request_overhead_byte_limit_exceeded") {
            try request.validate(externalVideoProvided: true, inputBudget: budget(overhead: data.count - 1))
        }
    }

    @Test(arguments: [1, 2, 3])
    func actualBase64PaddingReservesBothNativeCopies(_ count: Int) throws {
        var request = request()
        request.videoBase64 = Data(repeating: 0xff, count: count).base64EncodedString()
        let policy = budget(inline: 3, total: 4)
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        if count <= 2 {
            let decoded = try HanlinMediaIntelligenceRequest.decode(json, inputBudget: policy)
            #expect(try HanlinMediaIntelligenceRequest.bytes(try #require(decoded.videoBase64),
                inputBudget: policy).count == count)
        } else {
            // Two and three bytes share the same four-character Base64 length.
            // Only the actual decoded size distinguishes the two-copy boundary.
            expectInvalid("media_total_snapshot_byte_limit_exceeded") {
                _ = try HanlinMediaIntelligenceRequest.decode(json, inputBudget: policy)
            }
        }
    }

    @Test(arguments: [
        #"{"operation":"capabilities","inputBudget":{"maximumFileInputByteCount":999}}"#,
        #"{"operation":"capabilities","maximumTotalSnapshotByteCount":999}"#
    ])
    func requestJSONCannotOverrideTrustedPolicy(_ json: String) {
        expectInvalid("media_intelligence_unknown_irrelevant_or_null_parameter") {
            _ = try HanlinMediaIntelligenceRequest.decode(json, inputBudget: budget())
        }
    }

    @Test
    func originalEntrySignaturesAndPassiveDiscoveryRemainAvailable() async throws {
        let decode: (String, Bool) throws -> HanlinMediaIntelligenceRequest = HanlinMediaIntelligenceRequest.decode
        let request = try decode(#"{"operation":"capabilities"}"#, false)
        let validate: (Bool) throws -> Void = request.validate
        try validate(false)
        let service = HanlinAppleMediaIntelligenceService()
        let execute: @Sendable (HanlinMediaIntelligenceRequest, HanlinAppleResourceInput?) async throws -> HanlinMediaIntelligenceResult = service.execute
        let original = try await execute(request, nil)
        let bounded = try await service.execute(request, inputBudget: budget())
        #expect(original.operation == bounded.operation && bounded.operation == .capabilities)
        #expect(original.capabilities?.modelReadiness == bounded.capabilities?.modelReadiness)
        #expect(bounded.sourceIdentifier == nil && bounded.sourceDuration == nil && bounded.keyFrame == nil)
    }

    #if canImport(MediaIntelligence) && canImport(AVFoundation)
    @available(macOS 27.0, iOS 27.0, *)
    @Test(arguments: [false, true])
    func originalBoundedSnapshotRejectsEachInputKindBeforeNativeParsing(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data(repeating: 0x31, count: 33)
        let url = directory.appendingPathComponent("input.bin")
        try bytes.write(to: url)
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let policy = budget(inline: inline ? 32 : 64, file: inline ? 64 : 32, total: 256)
        let admittedRequest = request()
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleMediaIntelligenceService().execute(admittedRequest, input: input, inputBudget: policy)
        }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["input.bin"])
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test(arguments: [false, true])
    func combinedCopyAllowanceBoundsTheFirstActualRead(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data(repeating: 0x32, count: 33)
        let url = directory.appendingPathComponent("input.bin")
        try bytes.write(to: url)
        let policy = budget(inline: 64, file: 64, total: 65)
        #expect(policy.maximumInputCount == 1)
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let admittedRequest = request()
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleMediaIntelligenceService().execute(admittedRequest, input: input, inputBudget: policy)
        }
        #expect(try Data(contentsOf: url) == bytes)
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test(arguments: [false, true])
    func realNativeVideoUsesOneInputAndExactTwoCopyBudget(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try await makeVideoFixture(in: directory)
        let bytes = try Data(contentsOf: url)
        #expect(bytes.count > 1)
        let policy = budget(inline: inline ? bytes.count : 1, file: inline ? 1 : bytes.count,
            total: bytes.count * 2)
        #expect(policy.maximumInputCount == 1)
        let service = HanlinAppleMediaIntelligenceService()
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        var request = request()
        request.sourceIdentifier = "מקור-וידאו-" + (inline ? "data" : "file")
        let admittedRequest = request
        let result = try await service.execute(admittedRequest, input: input, inputBudget: policy)
        #expect(result.sourceIdentifier == admittedRequest.sourceIdentifier)
        #expect(result.sourceDuration?.seconds == 4)
        let time = try #require(result.keyFrame)
        let seconds = try #require(time.seconds)
        #expect(time.kind == "numeric" && Int64(time.value) != nil)
        #expect(seconds >= 0 && seconds <= 4.001)
        #expect(try Data(contentsOf: url) == bytes)

        // A private format copy does not turn an authorized Data source into a
        // second file input. Conversely, the file allowance cannot admit Data.
        let opposite: HanlinAppleResourceInput = inline ? .fileURL(url) : .data(bytes)
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await service.execute(admittedRequest, input: opposite, inputBudget: policy)
        }
        if inline {
            request.videoBase64 = bytes.base64EncodedString()
            try request.validate(inputBudget: policy)
        }
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        print("HANLIN_MEDIA_INTELLIGENCE_INPUT_NATIVE kind=\(inline ? "data" : "file") source_bytes=\(bytes.count) combined_budget=\(policy.maximumTotalSnapshotByteCount) authorized_inputs=1 source_sha256=\(digest) keyframe_seconds=\(seconds) source_duration=4 original_preserved=true")
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func cancellationPrecedesUnissuedResourceWithTrustedBudget() async {
        let admittedRequest = request()
        let policy = budget()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMediaIntelligenceService().execute(admittedRequest,
                input: .fileURL(URL(fileURLWithPath: "/unissued-media-intelligence-fixture")), inputBudget: policy)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @MainActor
    private func makeVideoFixture(in directory: URL) async throws -> URL {
        let url = directory.appendingPathComponent("video.mov")
        let settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240]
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
    }
    private enum FixtureError: Error { case unsupportedVideo, pixelBuffer }
    #endif

    private func request() -> HanlinMediaIntelligenceRequest {
        var value = HanlinMediaIntelligenceRequest(operation: .keyFrame)
        value.sourceIdentifier = "source"
        return value
    }

    private func budget(inline: Int = 64, file: Int = 64, total: Int = 128,
                        overhead: Int = 256) -> HanlinAppleMediaInputBudget {
        .init(maximumInlineInputByteCount: inline, maximumTotalInlineInputByteCount: inline,
            maximumFileInputByteCount: file, maximumTotalSnapshotByteCount: total,
            maximumInputCount: 1, maximumRequestOverheadByteCount: overhead)
    }

    private func fixtureDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "hanlin-media-intelligence-input-fixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        return url
    }

    private func expectInvalid(_ expected: String, operation: () throws -> Void) {
        do { try operation(); Issue.record("Expected original input admission error: \(expected)") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let message) { #expect(message == expected) }
        catch { Issue.record("Unexpected error: \(error)") }
    }

    private func expectInvalid(_ expected: String, operation: () async throws -> Void) async {
        do { try await operation(); Issue.record("Expected original input admission error: \(expected)") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let message) { #expect(message == expected) }
        catch { Issue.record("Unexpected error: \(error)") }
    }
}
