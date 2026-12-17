import Foundation
import AVFoundation
import Speech
import SoundAnalysis
import Testing
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor MediaAttachmentReadProbe {
    var count = 0
    func read() -> Data { count += 1; return Data([1, 2, 3]) }
}

@Suite("Original Apple media tool and host bindings", .serialized)
@MainActor
struct HanlinAppleMediaHostBridgeTests {
    @Test func nativeFractionalDefaultsSurviveProviderPreflight() throws {
        for (kind, literal) in [(AppleNativeTool.Kind.media, "0.1"), (.photos, "0.85")] {
            let tool = AppleNativeTool(kind: kind)
            let schema = ToolSchemaDecorator.decorate(schema: tool.openAIToolSchema(),
                profile: tool.catalogEntry.presentationProfile, progressSummaryRequired: false)
            let function = try #require(schema["function"] as? [String: Any])
            let parameters = try #require(function["parameters"] as? [String: Any])
            let bytes = try JSONSerialization.data(withJSONObject: parameters, options: [.sortedKeys])
            let json = String(decoding: bytes, as: UTF8.self)
            #expect(json.contains("\"default\":\(literal),") || json.contains("\"default\":\(literal)}"))
            #expect(try HanlinHostSchemaValidation.providerSchema(bytes) == bytes)
        }
        for raw in [#"{"default":0.10000000000000001}"#, #"{"maximum":9007199254740993}"#] {
            #expect(throws: HanlinHostSchemaValidation.Failure.lossyProjection) {
                _ = try HanlinHostSchemaValidation.providerSchema(Data(raw.utf8))
            }
        }
    }

    @Test func originalAdaptersInspectSuppliedLocalMedia() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        // A quarter-second of local PCM. No microphone, session, network or model is involved.
        do {
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_000))
            buffer.frameLength = 4_000
            let samples = try #require(buffer.floatChannelData?[0])
            for i in 0..<4_000 { samples[i] = Float(sin(Double(i) * 2 * .pi * 440 / 16_000) * 0.2) }
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
        }
        let bytes = try Data(contentsOf: url)
        let parameters = #"{"inputBase64":["\#(bytes.base64EncodedString())"]}"#
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "native-media-inspection", account: UUID().uuidString,
                workspace: "media", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let broker = HanlinHostServicesBroker.shared.systemServices
        let catalog = try await broker.invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"media","consumer":"agent"}"#, context: context)
        let catalogDecoder = JSONDecoder()
        catalogDecoder.dateDecodingStrategy = .iso8601
        let entries = try catalogDecoder.decode([HanlinAppleCapabilityDescriptor].self, from: Data(catalog.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinMediaOperation.allCases.map { "media." + $0.rawValue }))
        #expect(entries.allSatisfy { $0.toolIDs == ["apple_media"] && $0.exposure["builtinTool"] == "exposed" })
        let inspected = try await broker.executeApple(operationID: "media.inspect_asset", context: context, inputs: [.fileURL(url)])
        let asset = try #require(JSONDecoder().decode(HanlinMediaResult.self, from: Data(inspected.utf8)).asset)
        #expect(asset.duration.seconds == 0.25)
        #expect(asset.trackCount == 1)
        let appID = try HanlinAppID(validating: "media-read-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID)
        let tracks = try await swift.invokeApple(operationID: "media.list_tracks", parametersJSON: parameters)
        let track = try #require(JSONDecoder().decode(HanlinMediaResult.self, from: Data(tracks.utf8)).tracks.first)
        #expect(track.mediaType == AVMediaType.audio.rawValue)
        #expect(track.formats.first?.audioSampleRate == 16_000 && track.formats.first?.audioChannels == 1)

        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: ["media"])
        let metadata = try await expo.invoke(operation: "apple.invoke",
            payloadJSON: #"{"operationID":"media.read_metadata","parameters":\#(parameters)}"#)
        let values = try JSONDecoder().decode(HanlinMediaResult.self, from: Data(metadata.utf8))
        #expect(values.operation == .readMetadata && values.completionStatus == "completed")

        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: ["media"])
        let caps = #"{"operationID":"media.export_capabilities","parameters":{"inputBase64":["\#(bytes.base64EncodedString())"],"presetName":"\#(AVAssetExportPresetAppleM4A)"}}"#
        let reply: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "media", payloadJSON: caps) { response, error in
                if let response { continuation.resume(returning: response) }
                else { continuation.resume(throwing: NSError(domain: "MediaInspectionFixture", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "Missing native media response"])) }
            }
        }
        let capability = try #require(JSONDecoder().decode(HanlinMediaResult.self, from: Data(reply.utf8)).exportCapabilities.first)
        #expect(capability.presetName == AVAssetExportPresetAppleM4A)
        #expect(capability.fileTypes.contains(AVFileType.m4a.rawValue))
        #expect(try Data(contentsOf: url) == bytes)

        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "media.inspect_asset", parametersJSON: parameters,
                context: context, inputs: [.fileURL(url)])
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "media.list_tracks",
                parametersJSON: #"{"operation":"inspect_asset"}"#, context: context, inputs: [.fileURL(url)])
        }
    }

    @Test func invalidSoundInputsNeverReadAnAttachment() async throws {
        let reads = MediaAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let tool = AppleNativeTool(kind: .soundAnalysis)
        for input in [
            #"{"operationID":"sound_analysis.classifier_info","audioAttachment":"owned-audio"}"#,
            #"{"operationID":"sound_analysis.analyze_file","parameters":{"overlapFactor":1},"audioAttachment":"owned-audio"}"#,
            #"{"operationID":"sound_analysis.analyze_file","parameters":{"audioBase64":"AQID"},"audioAttachment":"owned-audio"}"#,
            #"{"operationID":"sound_analysis.analyze_file","parameters":{"minimumConfidence":null},"audioAttachment":"owned-audio"}"#,
            #"{"operationID":"sound_analysis.analyze_pcm","parameters":{"pcmFormat":{"sampleRate":48000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[]},"audioAttachment":"owned-audio"}"#
        ] {
            let result = await tool.execute(argumentsJSON: input, context: context)
            #expect(result.isError)
        }
        #expect(await reads.count == 0)
    }

    @Test func originalBrokerReportsTheActualAppleSoundClassifier() async throws {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "native-sound-host-tests", account: UUID().uuidString,
                workspace: "media", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let response = try await HanlinHostServicesBroker.shared.systemServices.executeApple(
            operationID: "sound_analysis.classifier_info", context: context)
        let result = try JSONDecoder().decode(HanlinSoundAnalysisResult.self, from: Data(response.utf8))
        let info = try #require(result.classifierInfo)
        let native = try SNClassifySoundRequest(classifierIdentifier: .version1)
        #expect(!info.knownClassifications.isEmpty)
        #expect(info.knownClassifications == native.knownClassifications)
        #expect(info.overlapFactor == native.overlapFactor)
        #expect(result.operation == .classifierInfo && result.completionStatus == "completed")
    }

    @Test func invalidSpeechInputsDoNotConsumeAttachmentsOrRequestPermission() async throws {
        let before = SFSpeechRecognizer.authorizationStatus()
        let reads = MediaAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let tool = AppleNativeTool(kind: .speech)
        for input in [
            #"{"operationID":"speech.supported_locales","audioAttachment":"owned-audio"}"#,
            #"{"operationID":"speech.transcribe_file","parameters":{"engine":"legacy","locale":"en-US","priority":"background"},"audioAttachment":"owned-audio"}"#,
            #"{"operationID":"speech.transcribe_file","parameters":{"locale":"en-US","audioBase64":"AQID"},"audioAttachment":"owned-audio"}"#,
            #"{"operationID":"speech.transcribe_file","parameters":{"locale":"en-US"},"audioAttachment":"/tmp/unissued-file.wav" ,"callerIdentity":"forged"}"#
        ] {
            let result = await tool.execute(argumentsJSON: input, context: context)
            #expect(result.isError)
        }
        #expect(await reads.count == 0)
        #expect(SFSpeechRecognizer.authorizationStatus() == before)
    }

    @Test func originalBrokerReadsRealSpeechAuthorizationAndExposesBothFamilies() async throws {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "native-media-host-tests", account: UUID().uuidString,
                workspace: "media", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let before = SFSpeechRecognizer.authorizationStatus()
        let broker = HanlinHostServicesBroker.shared.systemServices
        let response = try await broker.executeApple(operationID: "speech.authorization_status", context: context)
        let actual = try JSONDecoder().decode(HanlinSpeechOperationResult.self, from: Data(response.utf8))
        #expect(actual.operation == .authorizationStatus)
        #expect(actual.authorizationStatus != nil)
        #expect(SFSpeechRecognizer.authorizationStatus() == before)
        for (family, toolID) in [("speech", "apple_speech"), ("translation", "apple_translation"),
                                 ("sound_analysis", "apple_sound_analysis")] {
            let query = try JSONEncoder().encode(HanlinAppleCapabilityQuery(family: family))
            let catalog = try await broker.invokeApple(operation: "apple.catalog",
                payloadJSON: String(decoding: query, as: UTF8.self), context: context)
            let catalogDecoder = JSONDecoder()
            catalogDecoder.dateDecodingStrategy = .iso8601
            let descriptors = try catalogDecoder.decode([HanlinAppleCapabilityDescriptor].self, from: Data(catalog.utf8))
            #expect(!descriptors.isEmpty)
            #expect(descriptors.allSatisfy { $0.toolIDs.contains(toolID) && $0.exposure["agent"] == "exposed" })
        }
    }

    @Test func interactiveTranslationKeepsAnUnexecutedRequestInTheNativeRoute() async throws {
        let result = await AppleNativeTool(kind: .translation).execute(argumentsJSON:
            #"{"operationID":"translation.prepare_languages","parameters":{"sourceLanguage":"en","targetLanguage":"es"}}"#,
            context: NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.outcome == .rejectedByAvailability)
        let payload = try #require(JSONSerialization.jsonObject(with: Data(result.modelText.utf8)) as? [String: Any])
        #expect(payload["status"] as? String == "requiresInteractiveSession")
        #expect(payload["operationExecuted"] as? Bool == false)
        #expect(result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute && $0.route != nil })
        #expect(result.diagnostics.availabilityDecision == "awaiting-original-ui-session")
    }

    @Test func nativeMiniAppAdaptersDiscoverActualTranslationLanguagesThroughOneBroker() async throws {
        let appID = try HanlinAppID(validating: "native-media-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID)
        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: [])
        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: [])
        let invocation = #"{"operationID":"translation.supported_languages","parameters":{}}"#
        async let swiftValue = swift.invokeApple(operationID: "translation.supported_languages")
        async let expoValue = expo.invoke(operation: "apple.invoke", payloadJSON: invocation)
        let nativeValue: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "translation",
                payloadJSON: invocation) { response, error in
                if let response { continuation.resume(returning: response) }
                else { continuation.resume(throwing: NSError(domain: "NativeMediaBridgeFixture", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "No original response"])) }
            }
        }
        let values = try await [swiftValue, expoValue, nativeValue]
        let languages = try values.map {
            let result = try JSONDecoder().decode(HanlinTranslationResult.self, from: Data($0.utf8))
            #expect(result.operation == .supportedLanguages)
            return try #require(result.supportedLanguages).map(\.identifier)
        }
        #expect(!languages[0].isEmpty)
        #expect(languages[0] == languages[1] && languages[1] == languages[2])
    }
}
