import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Speech) && canImport(AVFoundation)
import Speech
import AVFoundation
import CoreMedia
#endif

@Suite("Apple Speech contracts and native discovery")
struct HanlinAppleSpeechTests {
    @Test(arguments: [
        #"{"operation":"transcribe_file","locale":"en-US"}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":null}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"not-base64"}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","engine":"detector"}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","engine":"legacy","ignoresResourceLimits":true}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","engine":"transcriber","requiresOnDeviceRecognition":false}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","transcriptionOptions":["punctuation"]}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","reportingOptions":["frequentFinalization"]}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","engine":"dictation","reportingOptions":["fastResults"]}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","attributeOptions":["audioTimeRange","audioTimeRange"]}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","contextualStrings":[""]}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","audioTrackID":0}"#,
        #"{"operation":"transcribe_file","locale":"en-US","audioBase64":"AA==","audioTrackID":2147483648}"#,
        #"{"operation":"detect_activity","audioBase64":"AA==","locale":"en-US"}"#,
        #"{"operation":"authorization_status","engine":"legacy"}"#,
        #"{"operation":"supported_locales","engine":"detector"}"#,
        #"{"operation":"install_assets","engine":"legacy","locale":"en-US"}"#,
        #"{"operation":"install_assets","engine":"dictation"}"#,
        #"{"operation":"install_assets","engine":"detector","locale":"en-US"}"#,
        #"{"operation":"reserve_locale","locale":" "}"#,
        #"{"operation":"reserved_locales","limit":1}"#,
        #"{"operation":"availability","engine":null}"#
    ])
    func invalidInputIsRejectedBeforePermissionModelsAndFiles(json: String) {
        #expect(throws: (any Error).self) { try HanlinSpeechOperationRequest.decode(json) }
    }

    @Test
    func nativeOptionsAndExternalAudioRemainExplicitWithoutProductQuotas() throws {
        var request = HanlinSpeechOperationRequest(operation: .transcribeFile)
        request.locale = "he-IL"; request.engine = .dictation
        request.contextualStrings = (0..<5_000).map { "Hanlin \($0)" }
        request.transcriptionOptions = [.punctuation, .emoji, .etiquetteReplacements]
        request.reportingOptions = [.volatileResults, .alternativeTranscriptions, .frequentFinalization]
        request.attributeOptions = [.audioTimeRange, .transcriptionConfidence]
        request.contentHints = [.farField, .atypicalSpeech]
        request.ignoresResourceLimits = true; request.audioTrackID = -7
        try request.validate(externalAudioProvided: true)
        request.audioBase64 = "AA=="
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
        let assets = try HanlinSpeechOperationRequest.decode(#"{"operation":"install_assets","engine":"detector"}"#)
        #expect(assets.effectiveEngine == .detector)
        let legacy = try HanlinSpeechOperationRequest.decode(
            #"{"operation":"transcribe_file","engine":"legacy","locale":"en-US","requiresOnDeviceRecognition":false,"reportPartialResults":false}"#,
            externalAudioProvided: true)
        #expect(legacy.requiresOnDeviceRecognition == false)
    }

    @Test
    func schemasMatchRequestKeysAndNativeResponseTypes() throws {
        for operation in HanlinSpeechOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "speech." + operation.rawValue))
            let object = try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8))
            let schema = try #require(object as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            let required = try #require(schema["required"] as? [String])
            #expect(required.contains("audioBase64") == operation.requiresAudio)
            #expect(descriptor.exposure["agent"] == "notExposed")
            #expect(descriptor.verification["E2E"] == "NOT_RUN")
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(declarations.contains("HanlinAppleSpeechTranscriptSegment"))
        #expect(declarations.contains("HanlinAppleSpeechAcousticFeature"))
    }

    #if canImport(Speech) && canImport(AVFoundation)
    @Test
    func actualLegacyDiscoveryMatchesInstalledSpeechWithoutPrompting() async throws {
        let service = HanlinAppleSpeechService()
        let authorization = try await service.execute(.init(operation: .authorizationStatus))
        #expect(authorization.authorizationStatus == HanlinAppleSpeechService.authorizationStatus())
        var request = HanlinSpeechOperationRequest(operation: .supportedLocales)
        request.engine = .legacy
        let result = try await service.execute(request)
        #expect(result.supportedLocales == SFSpeechRecognizer.supportedLocales().map(\.identifier).sorted())
        let reserved = try await service.execute(.init(operation: .reservedLocales))
        #expect(reserved.nativeMaximumReservedLocales == AssetInventory.maximumReservedLocales)
        let actualReserved = await AssetInventory.reservedLocales.map(\.identifier).sorted()
        #expect(reserved.reservedLocales == actualReserved)
    }

    @Test
    func actualDetectorAssetQueryHasNoLocaleOrInstallationSideEffect() async throws {
        var request = HanlinSpeechOperationRequest(operation: .assetStatus)
        request.engine = .detector
        let before = await AssetInventory.reservedLocales
        let result = try await HanlinAppleSpeechService().execute(request)
        let expected = await AssetInventory.status(forModules: [SpeechDetector()])
        #expect(result.assetStatus == HanlinAppleSpeechService.assetStatus(expected))
        #expect(result.effectiveLocale == nil)
        #expect(result.changed == nil)
        let after = await AssetInventory.reservedLocales
        #expect(after == before)
    }

    @Test
    func nativeAttributedTimingAndConfidenceKeepUTF16Offsets() throws {
        var text = AttributedString("שלום 🦉 native")
        let owl = try #require(text.range(of: "🦉"))
        var attributes = AttributeContainer()
        attributes[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self] = 0.875
        attributes[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] =
            CMTimeRange(start: CMTime(value: 25, timescale: 10), duration: CMTime(value: 4, timescale: 10))
        text[owl].mergeAttributes(attributes)
        let words = HanlinAppleSpeechService.words(text)
        let word = try #require(words.first { $0.text == "🦉" })
        #expect(word.utf16Location == 5)
        #expect(word.utf16Length == 2)
        #expect(word.confidence == 0.875)
        #expect(word.audioRange?.startSeconds == 2.5)
        #expect(word.audioRange?.durationSeconds == 0.4)
        #expect(words.map(\.text).joined() == "שלום 🦉 native")
        #expect(HanlinAppleSpeechService.timeRange(.invalid) == nil)
        #expect(HanlinAppleSpeechService.seconds(.indefinite) == nil)
    }

    @Test
    func cancellationAndUnauthorizedURLAreRejectedBeforeNativeAnalysis() async throws {
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleSpeechService().execute(.init(operation: .reservedLocales))
        }
        do { _ = try await work.value; Issue.record("Cancelled discovery must not publish a result") }
        catch is CancellationError {}
        var request = HanlinSpeechOperationRequest(operation: .detectActivity)
        request.companionEngine = .transcriber
        request.locale = "en-US"
        do {
            _ = try await HanlinAppleSpeechService().execute(request,
                input: .fileURL(URL(string: "https://example.invalid/audio.wav")!))
            Issue.record("Native file inputs must never fetch a remote URL")
        } catch is HanlinAppleDeviceServiceError {}
    }

    @Test
    func legacyCallbackOwnerHasOneTerminalStateAndDropsLateCallbacks() async throws {
        let pair = AsyncThrowingStream<HanlinAppleSpeechLegacyEvent, Error>.makeStream()
        let owner = HanlinAppleSpeechLegacyCall(continuation: pair.continuation)
        let partial = HanlinAppleSpeechLegacyEvent(transcript: .init(text: "draft", isFinal: false,
            audioRange: nil, finalizationTimeSeconds: nil, words: [], alternatives: []), metadata: nil)
        let final = HanlinAppleSpeechLegacyEvent(transcript: .init(text: "final", isFinal: true,
            audioRange: nil, finalizationTimeSeconds: nil, words: [], alternatives: []), metadata: nil)
        owner.publish(partial); owner.publish(final); owner.publish(partial); owner.cancel()
        var events: [String] = []
        for try await event in pair.stream { events.append(event.transcript.text) }
        #expect(events == ["draft", "final"])

        let cancelled = AsyncThrowingStream<HanlinAppleSpeechLegacyEvent, Error>.makeStream()
        let cancelledOwner = HanlinAppleSpeechLegacyCall(continuation: cancelled.continuation)
        cancelledOwner.cancel(); cancelledOwner.publish(final)
        do {
            for try await _ in cancelled.stream { Issue.record("Cancelled callback owner must not emit") }
            Issue.record("Cancelled callback owner must end with CancellationError")
        } catch is CancellationError {}
    }
    #endif
}

#if canImport(Speech) && canImport(AVFoundation)
extension HanlinAppleSpeechTests {
    @Test
    func actualNativeRetentionAcknowledgmentSurvivesLateCancellation() async throws {
        let task = Task {
            let response = try await HanlinAppleSpeechService().execute(.init(operation: .endModelRetention), progress: { event in
                if event.stage == "operationAcknowledged" {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            })
            return (response, Task.isCancelled)
        }
        let (response, cancelledAfterNativeReturn) = try await task.value
        #expect(cancelledAfterNativeReturn)
        #expect(response.operation == .endModelRetention)
        #expect(response.warnings.contains { $0.contains("native request to end model retention completed") })
    }
}
#endif
