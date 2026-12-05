import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(ShazamKit) && canImport(AVFoundation)
@preconcurrency import ShazamKit
@preconcurrency import AVFoundation
import CryptoKit
#endif

@Suite("Original Shazam input byte admission", .serialized)
struct HanlinAppleShazamInputAdmissionTests {
    @Test(arguments: [false, true])
    func trustedPolicyIsCheckedBeforeMalformedJSON(_ external: Bool) {
        expectInvalid("media_positive_input_budget_required") {
            _ = try HanlinShazamRequest.decode("{", externalAudioProvided: external,
                inputBudget: .init(maximumTotalInlineInputByteCount: 0))
        }
    }

    @Test(arguments: [false, true])
    func wireAdmissionPrecedesJSONAndMeasuresUTF8(_ external: Bool) throws {
        let policy = budget(inline: 9, totalInline: 9, total: 18)
        let maximum = try policy.maximumRequestByteCount()
        let tooLarge = String(repeating: "א", count: maximum / 2 + 1)
        #expect(tooLarge.count <= maximum && tooLarge.utf8.count > maximum)
        expectInvalid("media_request_byte_limit_exceeded") {
            _ = try HanlinShazamRequest.decode(tooLarge, externalAudioProvided: external, inputBudget: policy)
        }
        #expect(throws: (any Error).self) {
            try HanlinShazamRequest.decode(String(repeating: "x", count: maximum),
                externalAudioProvided: external, inputBudget: policy)
        }
    }

    @Test
    func externalAudioStillAdmitsInlineCustomCatalogAboveOptionsOnlyLimit() throws {
        var request = HanlinShazamRequest(operation: .matchAudio)
        request.catalog = .custom
        request.customCatalogBase64 = Data(repeating: 0x31, count: 9).base64EncodedString()
        let encoded = try #require(request.customCatalogBase64)
        let data = try encodedRequest(request)
        let overhead = data.count - encoded.utf8.count
        let policy = budget(inline: 9, totalInline: 9, total: 32, count: 2, overhead: overhead)
        #expect(data.count > policy.maximumRequestOverheadByteCount)
        // The shared external-only branch would incorrectly reject this valid
        // family envelope. Shazam retains its additional inline catalog source.
        expectInvalid("media_request_byte_limit_exceeded") {
            try policy.validateWireByteCount(data.count, externalInputs: true)
        }
        let decoded = try HanlinShazamRequest.decode(String(decoding: data, as: UTF8.self),
            externalAudioProvided: true, inputBudget: policy)
        #expect(decoded.customCatalogBase64 == encoded && !decoded.usesNetwork)
        let reservation = try decoded.validatedNonAudioAdmission(externalAudioProvided: true, inputBudget: policy)
        #expect(reservation.inputCount == 1 && reservation.inlineByteCount == 9)
        #expect(try reservation.maximumNextReadByteCount(for: .file) == 23)
    }

    @Test(arguments: ["מקור", "quote\"slash\\\n", "source"])
    func exactSerializedMetadataAndTypedTextStayBounded(_ identifier: String) throws {
        let signature = Data([0xff, 0xff, 0xff]).base64EncodedString()
        var request = HanlinShazamRequest(operation: .createCatalog)
        request.references = [.init(identifier: identifier, signatureBase64: signature, title: identifier)]
        let data = try encodedRequest(request)
        let overhead = data.count - signature.utf8.count
        try request.validate(inputBudget: budget(overhead: overhead))
        let decoded = try HanlinShazamRequest.decode(String(decoding: data, as: UTF8.self),
            inputBudget: budget(overhead: overhead))
        #expect(decoded.references?.first?.identifier == identifier)
        expectInvalid("media_request_overhead_byte_limit_exceeded") {
            try request.validate(inputBudget: budget(overhead: overhead - 1))
        }
        request.references = [.init(identifier: String(repeating: "א", count: 40), signatureBase64: signature)]
        expectInvalid("media_request_overhead_byte_limit_exceeded") {
            try request.validate(inputBudget: budget(overhead: 64))
        }
    }

    @Test(arguments: [2, 3])
    func actualPaddingAndRepeatedSignatureBytesConsumeAggregateAllowance(_ totalInline: Int) throws {
        var request = HanlinShazamRequest(operation: .createCatalog)
        request.references = [
            .init(identifier: "a", signatureBase64: Data([1]).base64EncodedString()),
            .init(identifier: "b", signatureBase64: Data([2, 3]).base64EncodedString())
        ]
        let policy = budget(inline: 3, totalInline: totalInline, total: 10, count: 2)
        // Both payloads encode to four characters. Actual decoded bytes enforce
        // the remaining one-byte boundary rather than an estimated Base64 size.
        if totalInline == 2 {
            expectInvalid("media_total_inline_input_byte_limit_exceeded") {
                try request.validate(inputBudget: policy)
            }
        } else {
            let actual = try request.validatedNonAudioAdmission(externalAudioProvided: false, inputBudget: policy)
            #expect(actual.inlineByteCount == 3 && actual.snapshotByteCount == 3 && actual.inputCount == 2)
        }
        request.references = [
            .init(identifier: "a", signatureBase64: Data([1, 2]).base64EncodedString()),
            .init(identifier: "b", signatureBase64: Data([1, 2]).base64EncodedString())
        ]
        expectInvalid("media_total_inline_input_byte_limit_exceeded") {
            try request.validate(inputBudget: budget(inline: 3, totalInline: 3, total: 10, count: 2))
        }
    }

    @Test(arguments: [false, true])
    func signatureCatalogAndReferenceSourcesEachConsumeAnInputSlot(_ references: Bool) throws {
        var request = HanlinShazamRequest(operation: references ? .createCatalog : .matchSignature)
        if references {
            request.references = [.init(identifier: "a", signatureBase64: "AQ=="),
                                  .init(identifier: "b", signatureBase64: "AQ==")]
        } else {
            request.signatureBase64 = "AQ=="; request.catalog = .custom; request.customCatalogBase64 = "Ag=="
        }
        expectInvalid("media_input_count_limit_exceeded") {
            try request.validate(inputBudget: budget(count: 1))
        }
        try request.validate(inputBudget: budget(count: 2))
    }

    @Test(arguments: ["audio", "signature", "custom_catalog", "reference_signature"])
    func malformedBase64PreservesOriginalFamilyErrors(_ field: String) {
        var request: HanlinShazamRequest
        switch field {
        case "audio":
            request = .init(operation: .generateSignature); request.audioBase64 = "??"
        case "signature":
            request = .init(operation: .signatureInfo); request.signatureBase64 = "??"
        case "custom_catalog":
            request = .init(operation: .catalogInfo); request.catalog = .custom; request.customCatalogBase64 = "??"
        default:
            request = .init(operation: .createCatalog)
            request.references = [.init(identifier: "a", signatureBase64: "??")]
        }
        expectInvalid("shazam_" + field + "_requires_nonempty_base64") {
            try request.validate(inputBudget: budget())
        }
    }

    @Test(arguments: [
        #"{"operation":"catalog_info","catalog":"shazam","inputBudget":{"maximumInputCount":999}}"#,
        #"{"operation":"catalog_info","catalog":"shazam","maximumTotalSnapshotByteCount":999}"#
    ])
    func serializedPolicyCannotReplaceTrustedAdmission(_ json: String) {
        expectInvalid("shazam_unknown_or_irrelevant_field") {
            _ = try HanlinShazamRequest.decode(json, inputBudget: budget())
        }
    }

    @Test
    func existingPublicSignaturesAndEarlyCancellationArePreserved() async throws {
        let decode: (String, Bool) throws -> HanlinShazamRequest = HanlinShazamRequest.decode
        let request = try decode(#"{"operation":"generate_signature"}"#, true)
        let validate: (Bool) throws -> Void = request.validate
        try validate(true)
        let service = HanlinAppleShazamService()
        let execute: @Sendable (HanlinShazamRequest, HanlinAppleResourceInput?) async throws -> HanlinShazamResult = service.execute
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await execute(request, .fileURL(URL(fileURLWithPath: "/unissued-shazam-input")))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(ShazamKit) && canImport(AVFoundation)
    @Test(arguments: [false, true])
    func originalSnapshotBoundsTheActualInputKindBeforeNativeParsing(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data(repeating: 0x31, count: 33)
        let url = directory.appendingPathComponent("input.bin")
        try bytes.write(to: url)
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let policy = budget(inline: inline ? 32 : 64, file: inline ? 64 : 32, total: 128)
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleShazamService().execute(.init(operation: .generateSignature),
                input: input, inputBudget: policy)
        }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["input.bin"])
    }

    @Test(arguments: [false, true])
    func inlineCatalogReservationBoundsTheFirstMixedAudioRead(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bytes = Data(repeating: 0x32, count: 33)
        let url = directory.appendingPathComponent("input.bin")
        try bytes.write(to: url)
        var request = HanlinShazamRequest(operation: .matchAudio)
        request.catalog = .custom
        request.customCatalogBase64 = Data([1, 2, 3, 4]).base64EncodedString()
        let admittedRequest = request
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let policy = budget(inline: 64, totalInline: 64, file: 64, total: 36, count: 2)
        let reserved = try request.validatedNonAudioAdmission(externalAudioProvided: true, inputBudget: policy)
        #expect(try reserved.maximumNextReadByteCount(for: inline ? .inline : .file) == 32)
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleShazamService().execute(admittedRequest, input: input, inputBudget: policy)
        }
        #expect(try Data(contentsOf: url) == bytes)
    }

    @Test(arguments: [false, true])
    func actualNativeSignatureUsesExactAuthorizedInputBudget(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try makeAudioFixture(in: directory)
        let bytes = try Data(contentsOf: url)
        let policy = budget(inline: inline ? bytes.count : 1, totalInline: inline ? bytes.count : 1,
                            file: inline ? 1 : bytes.count, total: bytes.count, count: 1)
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let service = HanlinAppleShazamService()
        let result = try await service.execute(.init(operation: .generateSignature), input: input, inputBudget: policy)
        let signature = try #require(result.signature)
        #expect(signature.durationSeconds > 5 && signature.durationSeconds <= 8.1)
        #expect(try Data(contentsOf: url) == bytes)
        let opposite: HanlinAppleResourceInput = inline ? .fileURL(url) : .data(bytes)
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await service.execute(.init(operation: .generateSignature), input: opposite, inputBudget: policy)
        }
        print("HANLIN_SHAZAM_INPUT_NATIVE kind=\(inline ? "data" : "file") source_bytes=\(bytes.count) total_budget=\(policy.maximumTotalSnapshotByteCount) inputs=1 signature_seconds=\(signature.durationSeconds) source_sha256=\(digest(bytes)) original_preserved=true")
    }

    @Test(arguments: [false, true])
    func actualCustomCatalogAndAudioShareExactAggregateBudget(_ inline: Bool) async throws {
        let directory = try fixtureDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try makeAudioFixture(in: directory)
        let bytes = try Data(contentsOf: url)
        let service = HanlinAppleShazamService()
        // Fixture preparation uses the existing original service and native
        // custom catalog, with no Apple-catalog query or replacement recognizer.
        let generated = try #require(try await service.execute(.init(operation: .generateSignature),
            input: .fileURL(url), inputBudget: budget(file: bytes.count, total: bytes.count, count: 1)).signature)
        let signatureBytes = try #require(Data(base64Encoded: generated.dataBase64))
        var create = HanlinShazamRequest(operation: .createCatalog)
        create.references = [.init(identifier: "מקור-native", signatureBase64: generated.dataBase64,
                                   title: "חתימה מקומית", artist: "Hanlin fixture")]
        let signaturePolicy = budget(inline: signatureBytes.count, totalInline: signatureBytes.count,
                                     total: signatureBytes.count, count: 1)
        let created = try await service.execute(create, inputBudget: signaturePolicy)
        let catalogBase64 = try #require(created.customCatalogBase64)
        let catalogBytes = try #require(Data(base64Encoded: catalogBase64))

        var info = HanlinShazamRequest(operation: .signatureInfo)
        info.signatureBase64 = generated.dataBase64
        #expect(try await service.execute(info, inputBudget: signaturePolicy).signature == generated)
        var catalogInfo = HanlinShazamRequest(operation: .catalogInfo)
        catalogInfo.catalog = .custom; catalogInfo.customCatalogBase64 = catalogBase64
        #expect(try await service.execute(catalogInfo, inputBudget: budget(inline: catalogBytes.count,
            totalInline: catalogBytes.count, total: catalogBytes.count, count: 1)).catalogInfo == created.catalogInfo)

        var query = HanlinShazamRequest(operation: .matchAudio)
        query.catalog = .custom; query.customCatalogBase64 = catalogBase64; query.timeoutSeconds = 30
        let admittedQuery = query
        let sum = bytes.count + catalogBytes.count
        let policy = budget(inline: inline ? max(bytes.count, catalogBytes.count) : catalogBytes.count,
            totalInline: inline ? sum : catalogBytes.count, file: inline ? 1 : bytes.count,
            total: sum, count: 2)
        let input: HanlinAppleResourceInput = inline ? .data(bytes) : .fileURL(url)
        let match = try #require(try await service.execute(admittedQuery, input: input, inputBudget: policy).match)
        #expect(match.status == "match" && match.catalog.source == .custom && !query.usesNetwork)
        let item = try #require(match.items.first { $0.customIdentifier == "מקור-native" })
        #expect(item.title == "חתימה מקומית" && item.appleMusicURL == nil && item.shazamID == nil)
        #expect(try Data(contentsOf: url) == bytes)

        let oneLess = budget(inline: policy.maximumInlineInputByteCount,
            totalInline: policy.maximumTotalInlineInputByteCount, file: policy.maximumFileInputByteCount,
            total: sum - 1, count: 2)
        await expectInvalid("apple_resource_byte_limit_exceeded") {
            _ = try await service.execute(admittedQuery, input: input, inputBudget: oneLess)
        }
        var signatureQuery = query
        signatureQuery.operation = .matchSignature; signatureQuery.signatureBase64 = generated.dataBase64
        let binarySum = signatureBytes.count + catalogBytes.count
        let signatureMatch = try #require(try await service.execute(signatureQuery, inputBudget: budget(
            inline: max(signatureBytes.count, catalogBytes.count), totalInline: binarySum,
            total: binarySum, count: 2)).match)
        #expect(signatureMatch.items.contains { $0.customIdentifier == "מקור-native" })
        print("HANLIN_SHAZAM_MIXED_INPUT_NATIVE kind=\(inline ? "data" : "file") audio_bytes=\(bytes.count) catalog_bytes=\(catalogBytes.count) total_budget=\(sum) inputs=2 native_match=\(match.status) source_sha256=\(digest(bytes)) original_preserved=true")
    }

    // Same deterministic local PCM fixture technique as the accepted original
    // Shazam suite. It writes only within this case's newly created UUID root.
    private func makeAudioFixture(in directory: URL) throws -> URL {
        let rate = 48_000.0
        let count = AVAudioFrameCount(rate * 8)
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        buffer.frameLength = count
        let samples = try #require(buffer.floatChannelData)[0]
        for index in 0..<Int(count) {
            let time = Double(index) / rate
            let section = floor(time * 4)
            let base = 150 + section.truncatingRemainder(dividingBy: 11) * 51
            let envelope = 0.55 + 0.45 * sin(2 * .pi * time * 2)
            let tone = sin(2 * .pi * (base * time + 35 * time * time))
            let overtone = sin(2 * .pi * ((base * 2.73) * time + 71 * time * time))
            let rhythm = sin(2 * .pi * (1_300 + 130 * section) * time) * exp(-10 * time.truncatingRemainder(dividingBy: 0.25))
            samples[index] = Float(0.28 * envelope * tone + 0.18 * overtone + 0.12 * rhythm)
        }
        let url = directory.appendingPathComponent("audio.wav")
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }

    private func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
    #endif

    private func budget(inline: Int = 64, totalInline: Int = 128, file: Int = 64,
                        total: Int = 256, count: Int = 8, overhead: Int = 512) -> HanlinAppleMediaInputBudget {
        .init(maximumInlineInputByteCount: inline, maximumTotalInlineInputByteCount: totalInline,
              maximumFileInputByteCount: file, maximumTotalSnapshotByteCount: total,
              maximumInputCount: count, maximumRequestOverheadByteCount: overhead)
    }

    private func encodedRequest(_ request: HanlinShazamRequest) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        return try encoder.encode(request)
    }

    private func fixtureDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "hanlin-shazam-input-fixture-" + UUID().uuidString, isDirectory: true)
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
