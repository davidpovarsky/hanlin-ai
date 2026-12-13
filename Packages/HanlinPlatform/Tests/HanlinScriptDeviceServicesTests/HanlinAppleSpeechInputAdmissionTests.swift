import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Speech) && canImport(AVFoundation)
@preconcurrency import AVFoundation
import CryptoKit
#endif

@Suite("Original Speech file input admission")
struct HanlinAppleSpeechInputAdmissionTests {
    @Test func filePolicyPreservesOriginalMediaDefaultsAndSeparatePCMPolicy() throws {
        let file = HanlinSpeechOperationRequest.defaultFileInputBudget
        let media = HanlinAppleMediaInputBudget.standard
        #expect(file.maximumRequestOverheadByteCount == 32 * 1_024 * 1_024)
        #expect(file.maximumInlineInputByteCount == media.maximumInlineInputByteCount)
        #expect(file.maximumTotalInlineInputByteCount == media.maximumTotalInlineInputByteCount)
        #expect(file.maximumFileInputByteCount == media.maximumFileInputByteCount)
        #expect(file.maximumTotalSnapshotByteCount == media.maximumTotalSnapshotByteCount)
        #expect(file.maximumInputCount == media.maximumInputCount)
        #expect(HanlinAppleSpeechStreamLimits.standard.maximumWireBytes == 24 * 1_024 * 1_024)
        #expect(HanlinAppleSpeechStreamLimits.standard.maximumContextBytes == 64 * 1_024)
        try file.validate()
    }

    @Test(arguments: [false, true])
    func trustedPolicyIsCheckedBeforeMalformedJSON(_ external: Bool) {
        expectInvalid("media_positive_input_budget_required") {
            _ = try HanlinSpeechOperationRequest.decode("{", externalAudioProvided: external,
                inputBudget: budget(inline: 0))
        }
        expectInvalid("media_input_budget_arithmetic_overflow") {
            _ = try HanlinSpeechOperationRequest.decode("{", externalAudioProvided: external,
                inputBudget: budget(totalInline: Int.max, total: Int.max))
        }
    }

    @Test(arguments: [false, true])
    func rawUTF8BoundRunsBeforeJSONForBothResourceChannels(_ external: Bool) throws {
        let policy = budget(inline: 3, totalInline: 3, total: 3, count: 1, overhead: 24)
        let maximum = external ? policy.maximumRequestOverheadByteCount : try policy.maximumRequestByteCount()
        let exact = String(repeating: "é", count: maximum / 2)
        #expect(exact.utf8.count == maximum && exact.count < maximum)
        do {
            _ = try HanlinSpeechOperationRequest.decode(exact, externalAudioProvided: external, inputBudget: policy)
            Issue.record("Malformed JSON unexpectedly decoded")
        } catch {
            // The exact boundary reached Foundation; it was not rejected by
            // the pre-Data size guard, while the larger string below must be.
            #expect((error as NSError).domain == NSCocoaErrorDomain)
        }
        expectInvalid("media_request_byte_limit_exceeded") {
            _ = try HanlinSpeechOperationRequest.decode(exact + "é", externalAudioProvided: external, inputBudget: policy)
        }
    }

    @Test(arguments: ["aggregateText", "emptyStrings", "options"])
    func typedCountsAndAggregateContextCannotEvadePreEncodingAdmission(_ variant: String) {
        var request = fileRequest(audio: "AA==")
        switch variant {
        case "aggregateText": request.contextualStrings = [String(repeating: "x", count: 65), String(repeating: "א", count: 33)]
        case "emptyStrings": request.contextualStrings = Array(repeating: "", count: 129)
        default: request.reportingOptions = Array(repeating: .volatileResults, count: 129)
        }
        expectInvalid("media_request_overhead_byte_limit_exceeded") {
            try request.validate(inputBudget: budget(overhead: 128))
        }
    }

    @Test(arguments: ["slash/and\\backslash", "line\ncontrol\tend", "עברית English"])
    func exactSerializedMetadataIncludesEscapingAndRetainsNativeOptions(_ context: String) throws {
        var request = fileRequest(audio: Data([255, 255, 255]).base64EncodedString())
        request.contextualStrings = [context]
        request.addsPunctuation = false
        let encoded = try encodedRequest(request)
        let overhead = encoded.count - (request.audioBase64?.utf8.count ?? 0)
        let policy = budget(overhead: overhead)
        try request.validate(inputBudget: policy)
        let decoded = try HanlinSpeechOperationRequest.decode(String(decoding: encoded, as: UTF8.self), inputBudget: policy)
        #expect(decoded.contextualStrings == [context] && decoded.addsPunctuation == false)
        #expect(decoded.audioBase64 == "////" && decoded.locale == "he-IL" && decoded.engine == .legacy)
        expectInvalid("media_request_overhead_byte_limit_exceeded") {
            try request.validate(inputBudget: budget(overhead: overhead - 1))
        }
    }

    @Test(arguments: [1, 2, 3])
    func actualDecodedPaddingControlsTheSingleAudioAllowance(_ count: Int) throws {
        let policy = budget(inline: count, totalInline: count, total: count, count: 1)
        let bytes = Data(repeating: 0x2a, count: count)
        let request = fileRequest(audio: bytes.base64EncodedString())
        try request.validate(inputBudget: policy)
        let actual = try HanlinSpeechOperationRequest.fileAudioData(request.audioBase64!,
            admission: HanlinAppleMediaInputAdmission(budget: policy))
        #expect(actual == bytes)
        let excessive = fileRequest(audio: Data(repeating: 0x2a, count: count + 1).base64EncodedString())
        expectInvalid("media_inline_input_byte_limit_exceeded") { try excessive.validate(inputBudget: policy) }
    }

    @Test(arguments: ["", "%%%", "A===", "AA==\n"])
    func malformedAudioRetainsTheOriginalSpeechError(_ encoded: String) {
        expectInvalid("speech_invalid_audio_base64") {
            try fileRequest(audio: encoded).validate(inputBudget: budget())
        }
    }

    @Test(arguments: [#""inputBudget":{"maximumInlineInputByteCount":999999}"#,
                      #""fileURL":"file:///unissued""#, #""grant":{"path":"/unissued"}"#])
    func serializedParametersCannotSupplyFilePolicyOrAuthority(_ field: String) throws {
        let original = try encodedRequest(fileRequest(audio: "AA=="))
        let json = String(String(decoding: original, as: UTF8.self).dropLast()) + "," + field + "}"
        expectInvalid("speech_unexpected_operation_parameter") {
            _ = try HanlinSpeechOperationRequest.decode(json, inputBudget: budget())
        }
    }

    #if canImport(Speech) && canImport(AVFoundation)
    @Test func originalPublicFunctionReferencesPreserveEarlyCancellation() async throws {
        let decode: (String, Bool) throws -> HanlinSpeechOperationRequest = HanlinSpeechOperationRequest.decode
        let request = try decode(String(decoding: encodedRequest(fileRequest(audio: "AA==")), as: UTF8.self), false)
        let validate: (Bool, Bool) throws -> Void = request.validate
        try validate(false, false)
        let service = HanlinAppleSpeechService()
        let execute: @Sendable (HanlinSpeechOperationRequest, HanlinAppleResourceInput?, HanlinAppleSpeechService.ProgressHandler?) async throws -> HanlinSpeechOperationResult = service.execute
        let external = fileRequest()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await execute(external, .fileURL(URL(fileURLWithPath: "/unissued-speech-input")), nil)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)])
    func actualResourceKindAndTotalAreBoundedBeforeAnyNativeModel(_ inline: Bool, _ totalBoundary: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data(repeating: 0x31, count: 33)
        let url = directory.appendingPathComponent("input.bin")
        try bytes.write(to: url)
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let policy = budget(inline: inline && !totalBoundary ? 32 : 64,
            file: !inline && !totalBoundary ? 32 : 64, total: totalBoundary ? 32 : 128)
        // Modern file preparation occurs before module construction or asset
        // lookup. This real over-budget resource must fail at that boundary.
        let request = fileRequest(engine: .transcriber)
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleSpeechService().execute(request, input: input, inputBudget: policy)
        }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["input.bin"])
    }

    @Test func invalidPolicyStopsBeforeLegacyAuthorizationOrUnissuedFileRead() async {
        let request = fileRequest()
        await expectInvalid("media_positive_input_budget_required") {
            _ = try await HanlinAppleSpeechService().execute(request,
                input: .fileURL(URL(fileURLWithPath: "/unissued-speech-input")), inputBudget: budget(file: 0))
        }
    }

    @Test(arguments: ["file", "data", "base64"])
    func realNativeWAVRemainsReadableAtExactInputBudget(_ mode: String) throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try makeAudioFixture(in: directory)
        let bytes = try Data(contentsOf: source)
        let isFile = mode == "file"
        let policy = budget(inline: isFile ? 1 : bytes.count, totalInline: isFile ? 1 : bytes.count,
            file: isFile ? bytes.count : 1, total: bytes.count, count: 1)
        let request = fileRequest(audio: mode == "base64" ? bytes.base64EncodedString() : nil)
        let input: HanlinAppleResourceInput? = mode == "base64" ? nil : (isFile ? .fileURL(source) : .data(bytes))
        try request.validate(externalAudioProvided: input != nil, inputBudget: policy)
        let snapshot = try HanlinAppleSpeechService.audioSnapshot(request, input: input, inputBudget: policy)
        defer { snapshot.cleanup() }
        guard case .fileURL(let snapshotURL) = snapshot.input else {
            Issue.record("Original Speech preparation did not return its file snapshot"); return
        }
        #expect(snapshotURL != source)
        #expect(try Data(contentsOf: snapshotURL) == bytes)
        let native = try AVAudioFile(forReading: snapshotURL)
        #expect(native.length == 320)
        #expect(native.processingFormat.sampleRate == 16_000 && native.processingFormat.channelCount == 1)
        let decoded = try #require(AVAudioPCMBuffer(pcmFormat: native.processingFormat, frameCapacity: 320))
        try native.read(into: decoded)
        #expect(decoded.frameLength == 320)
        #expect(try Data(contentsOf: source) == bytes)
        let opposite: HanlinAppleResourceInput = isFile ? .data(bytes) : .fileURL(source)
        expectInvalid("apple_resource_byte_limit_exceeded") {
            let unexpected = try HanlinAppleSpeechService.audioSnapshot(fileRequest(), input: opposite, inputBudget: policy)
            unexpected.cleanup()
        }
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        print("HANLIN_SPEECH_INPUT_NATIVE kind=\(mode) source_bytes=\(bytes.count) total_budget=\(policy.maximumTotalSnapshotByteCount) inputs=1 native_frames=\(native.length) sample_rate=\(native.processingFormat.sampleRate) source_sha256=\(digest) original_preserved=true analyzer_created=false")
    }

    private func makeAudioFixture(in directory: URL) throws -> URL {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 320))
        buffer.frameLength = 320
        let samples = try #require(buffer.floatChannelData)[0]
        for index in 0..<320 { samples[index] = Float(sin(2 * .pi * 440 * Double(index) / 16_000) * 0.25) }
        let url = directory.appendingPathComponent("input.wav")
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }
    #endif

    private func fileRequest(audio: String? = nil, engine: HanlinSpeechEngine = .legacy) -> HanlinSpeechOperationRequest {
        var request = HanlinSpeechOperationRequest(operation: .transcribeFile)
        request.engine = engine; request.locale = "he-IL"; request.audioBase64 = audio
        return request
    }

    private func budget(inline: Int = 64, totalInline: Int = 128, file: Int = 64,
                        total: Int = 256, count: Int = 8, overhead: Int = 512) -> HanlinAppleMediaInputBudget {
        .init(maximumInlineInputByteCount: inline, maximumTotalInlineInputByteCount: totalInline,
              maximumFileInputByteCount: file, maximumTotalSnapshotByteCount: total,
              maximumInputCount: count, maximumRequestOverheadByteCount: overhead)
    }

    private func encodedRequest(_ request: HanlinSpeechOperationRequest) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        return try encoder.encode(request)
    }

    private func fixtureDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "hanlin-speech-input-fixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        return url
    }

    private func expectInvalid(_ expected: String, operation: () throws -> Void) {
        do { try operation(); Issue.record("Expected original input error: \(expected)") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let message) { #expect(message == expected) }
        catch { Issue.record("Unexpected error: \(error)") }
    }

    private func expectInvalid(_ expected: String, operation: () async throws -> Void) async {
        do { try await operation(); Issue.record("Expected original input error: \(expected)") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let message) { #expect(message == expected) }
        catch { Issue.record("Unexpected error: \(error)") }
    }
}
