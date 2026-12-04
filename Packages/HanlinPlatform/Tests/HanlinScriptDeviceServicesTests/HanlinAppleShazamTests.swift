import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(ShazamKit) && canImport(AVFoundation)
@preconcurrency import ShazamKit
@preconcurrency import AVFoundation
#endif

@Suite(.serialized)
struct HanlinAppleShazamTests {
    @Test(arguments: [
        #"{"operation":"generate_signature"}"#,
        #"{"operation":"generate_signature","audioBase64":""}"#,
        #"{"operation":"generate_signature","audioBase64":"AA==","url":"file:///private"}"#,
        #"{"operation":"signature_info","signatureBase64":"?"}"#,
        #"{"operation":"signature_info","signatureBase64":"AA==","catalog":"shazam"}"#,
        #"{"operation":"catalog_info"}"#,
        #"{"operation":"catalog_info","catalog":"custom"}"#,
        #"{"operation":"catalog_info","catalog":"shazam","customCatalogBase64":"AA=="}"#,
        #"{"operation":"match_signature","signatureBase64":"AA=="}"#,
        #"{"operation":"match_signature","signatureBase64":"AA==","catalog":"shazam","timeoutSeconds":0}"#,
        #"{"operation":"match_signature","signatureBase64":"AA==","catalog":"shazam","timeoutSeconds":null}"#,
        #"{"operation":"slice_signature","signatureBase64":"AA==","startSeconds":-1,"durationSeconds":2}"#,
        #"{"operation":"slice_signature","signatureBase64":"AA==","startSeconds":0,"durationSeconds":0}"#,
        #"{"operation":"slice_signature","signatureBase64":"AA==","startSeconds":0,"durationSeconds":2,"strideSeconds":0}"#,
        #"{"operation":"slice_signature","signatureBase64":"AA==","startSeconds":0,"durationSeconds":2,"maximumSlices":0}"#,
        #"{"operation":"create_catalog","references":[]}"#,
        #"{"operation":"create_catalog","references":[{"identifier":"a","signatureBase64":"AA==","url":"https://example.com"}]}"#,
        #"{"operation":"create_catalog","references":[{"identifier":"a","signatureBase64":"AA=="},{"identifier":"a","signatureBase64":"AA=="}]}"#
    ])
    func invalidPayloadFailsBeforeNativeAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinShazamRequest.decode(json) }
    }

    @Test
    func requestAuthorityAndNativeCatalogChoiceAreExplicit() throws {
        var request = HanlinShazamRequest(operation: .matchAudio)
        request.catalog = .shazam
        try request.validate(externalAudioProvided: true)
        #expect(request.usesNetwork)
        request.audioBase64 = "AA=="
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
        request.audioBase64 = nil
        request.catalog = .custom; request.customCatalogBase64 = "AA=="
        try request.validate(externalAudioProvided: true)
        #expect(!request.usesNetwork)
        request.timeoutSeconds = .infinity
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
        request.timeoutSeconds = Double.greatestFiniteMagnitude
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
        request.timeoutSeconds = Double(Int64.max)
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
    }

    @Test
    func catalogSchemaDescribesEveryOperationWithoutClaimingHostExposure() throws {
        let entries = HanlinAppleCapabilityCatalog.shazamOperations
        #expect(Set(entries.map(\.operationID)) == Set(HanlinShazamOperation.allCases.map { "shazam." + $0.rawValue }))
        for operation in HanlinShazamOperation.allCases {
            let entry = try #require(entries.first { $0.operationID == "shazam." + operation.rawValue })
            let schema = try entry.requestSchemaObject()
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(!entry.mayRequestSystemPermission)
            #expect(entry.requiredEntitlements.isEmpty)
            #expect(entry.exposure["builtinTool"] == "notExposed")
            #expect(entry.exposure["agent"] == "notExposed")
        }
    }

    @Test
    func cancellationIsObservedBeforeNativeResourceAccess() async throws {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleShazamService().execute(.init(operation: .generateSignature),
                input: .fileURL(URL(fileURLWithPath: "/not-a-real-authorized-resource")))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(ShazamKit) && canImport(AVFoundation)
    @Test
    func actualSignatureGenerationUsesOriginalBytesAndPreservesSource() async throws {
        let file = try makeAudioFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let original = try Data(contentsOf: file)
        let service = HanlinAppleShazamService()
        let result = try await service.execute(.init(operation: .generateSignature), input: .fileURL(file))
        let signature = try #require(result.signature)
        #expect(signature.durationSeconds > 5 && signature.durationSeconds <= 8.1)
        let native = try SHSignature(dataRepresentation: #require(Data(base64Encoded: signature.dataBase64)))
        #expect(native.duration == signature.durationSeconds)
        var info = HanlinShazamRequest(operation: .signatureInfo); info.signatureBase64 = signature.dataBase64
        #expect(try await service.execute(info).signature == signature)
        var inline = HanlinShazamRequest(operation: .generateSignature); inline.audioBase64 = original.base64EncodedString()
        let inlineSignature = try #require(try await service.execute(inline).signature)
        #expect(abs(inlineSignature.durationSeconds - signature.durationSeconds) < 0.001)
        #expect(try Data(contentsOf: file) == original)
    }

    @Test
    func originalCustomCatalogReallyMatchesAndPreservesIdentity() async throws {
        let file = try makeAudioFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let service = HanlinAppleShazamService()
        let signature = try #require(try await service.execute(.init(operation: .generateSignature), input: .fileURL(file)).signature)
        var create = HanlinShazamRequest(operation: .createCatalog)
        create.references = [.init(identifier: "custom-אב-1", signatureBase64: signature.dataBase64, title: "מקור בדיקה", artist: "Hanlin fixture")]
        let catalog = try await service.execute(create)
        let bytes = try #require(catalog.customCatalogBase64)
        var inspect = HanlinShazamRequest(operation: .catalogInfo); inspect.catalog = .custom; inspect.customCatalogBase64 = bytes
        #expect(try await service.execute(inspect).catalogInfo == catalog.catalogInfo)
        var query = HanlinShazamRequest(operation: .matchSignature)
        query.signatureBase64 = signature.dataBase64; query.catalog = .custom; query.customCatalogBase64 = bytes
        query.timeoutSeconds = 30
        let result = try #require(try await service.execute(query).match)
        #expect(result.status == "match")
        let item = try #require(result.items.first)
        #expect(item.customIdentifier == "custom-אב-1")
        #expect(item.title == "מקור בדיקה")
        #expect(item.shazamID == nil && item.appleMusicID == nil && item.appleMusicURL == nil)
        #expect(item.confidence.isFinite && item.confidence >= 0 && item.confidence <= 1)
        #expect(result.catalog.source == .custom)
    }

    @Test
    func nativeSignatureSlicingProducesValidBoundedSegments() async throws {
        let file = try makeAudioFixture()
        defer { try? FileManager.default.removeItem(at: file) }
        let service = HanlinAppleShazamService()
        let signature = try #require(try await service.execute(.init(operation: .generateSignature), input: .fileURL(file)).signature)
        var request = HanlinShazamRequest(operation: .sliceSignature)
        request.signatureBase64 = signature.dataBase64
        request.startSeconds = 0; request.durationSeconds = 4; request.strideSeconds = 2; request.maximumSlices = 2
        let result = try await service.execute(request)
        #expect(result.slices.count == 2)
        for slice in result.slices {
            let native = try SHSignature(dataRepresentation: #require(Data(base64Encoded: slice.dataBase64)))
            #expect(native.duration == slice.durationSeconds)
            #expect(slice.durationSeconds > 0 && slice.durationSeconds <= 4.1)
        }
    }

    @Test
    func invalidOpaqueNativeDataDoesNotBecomeNoMatch() async {
        var request = HanlinShazamRequest(operation: .signatureInfo)
        request.signatureBase64 = Data("not a signature".utf8).base64EncodedString()
        await #expect(throws: (any Error).self) { try await HanlinAppleShazamService().execute(request) }
        request = .init(operation: .catalogInfo); request.catalog = .custom
        request.customCatalogBase64 = Data("not a catalog".utf8).base64EncodedString()
        await #expect(throws: (any Error).self) { try await HanlinAppleShazamService().execute(request) }
    }

    private func makeAudioFixture() throws -> URL {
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
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-shazam-fixture-" + UUID().uuidString + ".wav")
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
    #endif
}
