import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(AVFoundation) && canImport(AVFAudio) && canImport(Darwin)
@preconcurrency import AVFoundation
import AVFAudio
#endif

@Suite("Original media input byte admission", .serialized)
struct HanlinAppleMediaInputAdmissionTests {
    private static func budget(inline: Int = 64, totalInline: Int = 128,
                               file: Int = 1_024, total: Int = 2_048,
                               inputs: Int = 4, overhead: Int = 2_048) -> HanlinAppleMediaInputBudget {
        .init(maximumInlineInputByteCount: inline, maximumTotalInlineInputByteCount: totalInline,
            maximumFileInputByteCount: file, maximumTotalSnapshotByteCount: total,
            maximumInputCount: inputs, maximumRequestOverheadByteCount: overhead)
    }

    @Test(arguments: [
        (true, HanlinAppleMediaInputBudget(maximumInlineInputByteCount: 0), "positive_input_budget_required"),
        (true, .init(maximumInputCount: Int.max), "input_budget_arithmetic_overflow"),
        (false, .init(maximumInlineInputByteCount: 0), "positive_input_budget_required"),
        (false, .init(maximumInputCount: Int.max), "input_budget_arithmetic_overflow")
    ])
    func publicWireValidatorChecksTrustedPolicyBeforeEitherBranch(_ external: Bool,
        _ policy: HanlinAppleMediaInputBudget, _ reason: String) {
        #expect(throws: HanlinMediaRequest.invalid(reason)) {
            try policy.validateWireByteCount(0, externalInputs: external)
        }
    }

    @Test(arguments: [false, true])
    func publicWireValidatorPreservesExactAndExcessBoundaries(_ external: Bool) throws {
        let policy = Self.budget(inline: 3, totalInline: 3, file: 8, total: 8, inputs: 2, overhead: 128)
        let maximum: Int
        if external { maximum = policy.maximumRequestOverheadByteCount }
        else { maximum = try policy.maximumRequestByteCount() }
        try policy.validateWireByteCount(0, externalInputs: external)
        try policy.validateWireByteCount(maximum, externalInputs: external)
        for count in [-1, maximum + 1] {
            #expect(throws: HanlinMediaRequest.invalid("request_byte_limit_exceeded")) {
                try policy.validateWireByteCount(count, externalInputs: external)
            }
        }
    }

    @Test(arguments: [
        (HanlinAppleMediaInputBudget(maximumInlineInputByteCount: 0), "positive_input_budget_required"),
        (.init(maximumTotalInlineInputByteCount: 0), "positive_input_budget_required"),
        (.init(maximumFileInputByteCount: 0), "positive_input_budget_required"),
        (.init(maximumTotalSnapshotByteCount: 0), "positive_input_budget_required"),
        (.init(maximumInputCount: 0), "positive_input_budget_required"),
        (.init(maximumRequestOverheadByteCount: 0), "positive_input_budget_required"),
        (.init(maximumInlineInputByteCount: -1), "positive_input_budget_required"),
        (.init(maximumInputCount: Int.max), "input_budget_arithmetic_overflow"),
        (.init(maximumRequestOverheadByteCount: Int.max), "input_budget_arithmetic_overflow"),
        (.init(maximumTotalInlineInputByteCount: Int.max, maximumTotalSnapshotByteCount: Int.max),
            "input_budget_arithmetic_overflow")
    ])
    func invalidTrustedPoliciesFailBeforeJSON(_ policy: HanlinAppleMediaInputBudget, _ reason: String) {
        #expect(throws: HanlinMediaRequest.invalid(reason)) {
            try HanlinMediaRequest.decode("not JSON", inputBudget: policy)
        }
    }

    @Test(arguments: [(-1, "invalid_input_count"), (0, "invalid_input_count"),
                      (5, "input_count_limit_exceeded"), (Int.max, "input_count_limit_exceeded")])
    func externalInputCountsFailBeforeParameterAllocation(_ count: Int, _ reason: String) {
        #expect(throws: HanlinMediaRequest.invalid(reason)) {
            try HanlinMediaRequest.decode("not JSON", externalInputCount: count, inputBudget: Self.budget())
        }
    }

    @Test(arguments: [false, true])
    func rawWireAdmissionPrecedesMalformedJSON(_ external: Bool) throws {
        let policy = Self.budget(inline: 3, totalInline: 3, file: 8, total: 8, inputs: 2, overhead: 128)
        let maximum: Int
        if external { maximum = policy.maximumRequestOverheadByteCount }
        else { maximum = try policy.maximumRequestByteCount() }
        #expect(throws: HanlinMediaRequest.invalid("request_byte_limit_exceeded")) {
            try HanlinMediaRequest.decode(String(repeating: " ", count: maximum + 1),
                externalInputCount: external ? 1 : nil, inputBudget: policy)
        }
    }

    @Test func wireLimitsMeasureUTF8BytesRatherThanCharacters() throws {
        let policy = Self.budget(inline: 3, totalInline: 3, file: 8, total: 8, inputs: 1, overhead: 128)
        let maximum = try policy.maximumRequestByteCount()
        let text = String(repeating: "😀", count: maximum / 4 + 1)
        #expect(text.count < maximum && text.utf8.count > maximum)
        #expect(throws: HanlinMediaRequest.invalid("request_byte_limit_exceeded")) {
            try HanlinMediaRequest.decode(text, inputBudget: policy)
        }
    }

    @Test(arguments: [1, 2, 3])
    func actualDecodedBytesEnforceBase64PaddingBoundaries(_ count: Int) throws {
        let policy = Self.budget(inline: count, totalInline: count, total: count, inputs: 1)
        var request = HanlinMediaRequest(operation: .inspectAsset)
        request.inputBase64 = [Data(repeating: 255, count: count).base64EncodedString()]
        try request.validate(inputBudget: policy)
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinMediaRequest.decode(json, inputBudget: policy)
        #expect(decoded.inputBase64 == request.inputBase64)
        request.inputBase64 = [Data(repeating: 255, count: count + 1).base64EncodedString()]
        #expect(throws: HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")) {
            try request.validate(inputBudget: policy)
        }
    }

    @Test func aggregateInlineAllowanceAccountsForEachInputsPadding() throws {
        let policy = Self.budget(inline: 2, totalInline: 64, total: 128, inputs: 64, overhead: 8_192)
        var request = HanlinMediaRequest(operation: .compose)
        request.inputBase64 = Array(repeating: Data([1]).base64EncodedString(), count: 64)
        request.clips = (0..<64).map { .init(inputIndex: $0) }
        try request.validate(inputBudget: policy)
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        #expect(try HanlinMediaRequest.decode(json, inputBudget: policy).inputBase64?.count == 64)
        request.inputBase64?[63] = Data([1, 2]).base64EncodedString()
        #expect(throws: HanlinMediaRequest.invalid("total_inline_input_byte_limit_exceeded")) {
            try request.validate(inputBudget: policy)
        }
    }

    @Test(arguments: ["inputBudget", "maximumInputCount", "maximumFileInputByteCount", "outputURL"])
    func requestJSONCannotChoosePolicyOrIssueDestinations(_ key: String) throws {
        let json = String(decoding: try JSONSerialization.data(withJSONObject:
            ["operation": "inspect_asset", key: 1]), as: UTF8.self)
        #expect(throws: (any Error).self) {
            try HanlinMediaRequest.decode(json, externalInputCount: 1, inputBudget: Self.budget())
        }
    }

    @Test func typedValuesAndExactSerializedOptionBytesAreBothBounded() throws {
        let policy = Self.budget(inline: 100, totalInline: 100, total: 200, overhead: 96)
        var request = HanlinMediaRequest(operation: .readMetadata)
        request.metadataIdentifiers = [String(repeating: "x", count: 97)]
        #expect(throws: HanlinMediaRequest.invalid("request_overhead_byte_limit_exceeded")) {
            try request.validate(externalInputCount: 1, inputBudget: policy)
        }
        // The original encoder expands each control scalar to a JSON escape.
        // The raw value fits; its actual serialized options do not.
        request.metadataIdentifiers = [String(repeating: "\0", count: 20)]
        #expect(throws: HanlinMediaRequest.invalid("request_overhead_byte_limit_exceeded")) {
            try request.validate(externalInputCount: 1, inputBudget: policy)
        }
    }

    @Test func originalEntrySignaturesAndExactNativeOptionsRemainAvailable() throws {
        let decode: (String, Int?) throws -> HanlinMediaRequest = HanlinMediaRequest.decode
        let json = #"{"operation":"extract_frames","times":[{"value":"9007199254740993","timescale":30000}],"applyPreferredTransform":false,"outputMode":"inline"}"#
        let request = try decode(json, 1)
        let validate: (Int?) throws -> Void = request.validate
        try validate(1)
        let explicit = try HanlinMediaRequest.decode(json, externalInputCount: 1, inputBudget: .standard)
        #expect(explicit.times?.first?.value == "9007199254740993")
        #expect(explicit.applyPreferredTransform == false && explicit.outputMode == .inline)
        #expect(explicit.preciseTiming == nil && explicit.maximumSize == nil && explicit.imageQuality == nil)
        #expect(HanlinMediaRequest(operation: .exportAsset).effectiveOutputMode == .file)
        // Both signatures compile against the same public service, with the
        // progress callback still last; the functions are not invoked here.
        let service = HanlinAppleMediaService()
        let original: (HanlinMediaRequest, [HanlinAppleResourceInput], URL?, [URL],
            HanlinAppleMediaService.ProgressHandler?) async throws -> HanlinMediaResult = service.execute
        _ = original
    }

    #if canImport(AVFoundation) && canImport(AVFAudio) && canImport(Darwin)
    private actor ReadProgress {
        var counts: [Int] = []
        func append(_ event: HanlinMediaProgress) {
            if event.stage == "reading_inputs" { counts.append(event.completedUnitCount ?? -1) }
        }
    }

    @MainActor
    private static func fixture() throws -> (directory: URL, source: URL, bytes: Data) {
        let directory = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("HanlinMediaInput-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let source = directory.appendingPathComponent("original.wav")
        do {
            try writeNativeAudio(source)
            return (directory, source, try Data(contentsOf: source))
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    @MainActor
    private static func writeNativeAudio(_ url: URL) throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000, channels: 1, interleaved: false))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_600))
        buffer.frameLength = 1_600
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<1_600 { samples[index] = Float(sin(Double(index) * 2 * .pi * 440 / 16_000) * 0.2) }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }

    private static func compose() -> HanlinMediaRequest {
        var request = HanlinMediaRequest(operation: .compose)
        request.clips = [.init(inputIndex: 0), .init(inputIndex: 1)]
        return request
    }

    @Test @MainActor
    func actualFileAllowanceIsIndependentOfInlineTransportAllowance() async throws {
        let fixture = try Self.fixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let count = fixture.bytes.count
        let policy = Self.budget(inline: count - 1, totalInline: count - 1, file: count, total: count)
        let service = HanlinAppleMediaService()
        let result = try await service.execute(.init(operation: .listTracks),
            inputs: [.fileURL(fixture.source)], inputBudget: policy)
        let track = try #require(result.tracks.first)
        #expect(track.formats.first?.audioSampleRate == 16_000 && track.formats.first?.audioChannels == 1)
        await #expect(throws: HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")) {
            try await service.execute(.init(operation: .listTracks), inputs: [.data(fixture.bytes)], inputBudget: policy)
        }
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
    }

    @Test @MainActor
    func actualInlineBoundaryPreservesNativePCMForDataAndJSON() async throws {
        let fixture = try Self.fixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let count = fixture.bytes.count
        let policy = Self.budget(inline: count, totalInline: count, file: count, total: count)
        let service = HanlinAppleMediaService()
        let data = try await service.execute(.init(operation: .listTracks),
            inputs: [.data(fixture.bytes)], inputBudget: policy)
        var request = HanlinMediaRequest(operation: .listTracks)
        request.inputBase64 = [fixture.bytes.base64EncodedString()]
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinMediaRequest.decode(json, inputBudget: policy)
        let inline = try await service.execute(decoded, inputBudget: policy)
        let first = try #require(data.tracks.first), second = try #require(inline.tracks.first)
        #expect(first.timeRange == second.timeRange && first.timeRange.duration.seconds == 0.1)
        #expect(first.formats.first?.audioSampleRate == 16_000 && second.formats.first?.audioChannels == 1)
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
    }

    @Test @MainActor
    func originalBoundedCopyRejectsOversizeBeforeNativeAdmission() async throws {
        let fixture = try Self.fixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let count = fixture.bytes.count
        let policy = Self.budget(file: count - 1, total: count)
        let progress = ReadProgress()
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded")) {
            try await HanlinAppleMediaService().execute(.init(operation: .inspectAsset),
                inputs: [.fileURL(fixture.source)], inputBudget: policy) { await progress.append($0) }
        }
        #expect(await progress.counts == [0])
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
    }

    @Test @MainActor
    func repeatedFilesConsumeActualAggregateWithoutPublishingPartialOutput() async throws {
        let fixture = try Self.fixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let count = fixture.bytes.count, output = fixture.directory.appendingPathComponent("never-published.m4a")
        let policy = Self.budget(file: count, total: count * 2 - 1)
        let progress = ReadProgress()
        await #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded")) {
            try await HanlinAppleMediaService().execute(Self.compose(),
                inputs: [.fileURL(fixture.source), .fileURL(fixture.source)], outputURL: output,
                inputBudget: policy) { await progress.append($0) }
        }
        #expect(await progress.counts == [0, 1])
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
    }

    @Test(arguments: [false, true]) @MainActor
    func actualMixedReadsChargeOneTotalAndOnlyDataChargesInline(_ fileFirst: Bool) async throws {
        let fixture = try Self.fixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let count = fixture.bytes.count, output = fixture.directory.appendingPathComponent("never-published.m4a")
        let inputs: [HanlinAppleResourceInput] = fileFirst
            ? [.fileURL(fixture.source), .data(fixture.bytes)] : [.data(fixture.bytes), .fileURL(fixture.source)]
        let shortPolicy = Self.budget(inline: count, totalInline: count, file: count, total: count * 2 - 1)
        let rejected = ReadProgress()
        let expected: HanlinAppleDeviceServiceError = fileFirst
            ? HanlinMediaRequest.invalid("total_snapshot_byte_limit_exceeded")
            : .invalidRequest("apple_resource_byte_limit_exceeded")
        await #expect(throws: expected) {
            try await HanlinAppleMediaService().execute(Self.compose(), inputs: inputs,
                outputURL: output, inputBudget: shortPolicy) { await rejected.append($0) }
        }
        #expect(await rejected.counts == [0, 1])
        #expect(!FileManager.default.fileExists(atPath: output.path))

        let exact = Self.budget(inline: count, totalInline: count, file: count, total: count * 2)
        let admitted = ReadProgress()
        let task = Task {
            try await HanlinAppleMediaService().execute(Self.compose(), inputs: inputs,
                outputURL: output, inputBudget: exact) { event in
                await admitted.append(event)
                // Both real snapshots have been admitted. Stop at the original
                // cancellation boundary before the unrelated native export.
                if event.stage == "reading_inputs", event.completedUnitCount == 2 {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await admitted.counts == [0, 1, 2])
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
    }

    @Test @MainActor
    func cancellationStopsBeforeNextUnissuedResource() async throws {
        let fixture = try Self.fixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let output = fixture.directory.appendingPathComponent("never-published.m4a")
        let policy = Self.budget(file: fixture.bytes.count, total: fixture.bytes.count * 2)
        let progress = ReadProgress()
        let task = Task {
            try await HanlinAppleMediaService().execute(Self.compose(),
                inputs: [.fileURL(fixture.source), .fileURL(URL(string: "https://invalid.example/unissued-audio")!)],
                outputURL: output, inputBudget: policy) { event in
                await progress.append(event)
                if event.stage == "reading_inputs", event.completedUnitCount == 1 {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await progress.counts == [0, 1])
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
    }
    #endif
}
