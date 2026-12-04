import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Speech Host operation and resource admission")
struct HanlinAppleSpeechHostBindingTests {
    private static let pcm = #"{"engine":"dictation","locale":"en-US","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"int16","interleaved":true},"chunks":[{"framePosition":"9007199254740993","frameCount":1,"planes":["AAA="]},{"framePosition":"9007199254740994","frameCount":1,"planes":["AAA="]}]}"#
    private static let detectorPCM = #"{"companionEngine":"dictation","locale":"en-US","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"int16","interleaved":true},"chunks":[{"framePosition":"0","frameCount":1,"planes":["AAA="]}]}"#

    @Test(arguments: [
        ("speech.authorization_status", "{}", HanlinSpeechOperation.authorizationStatus),
        ("speech.request_authorization", "{}", .requestAuthorization),
        ("speech.supported_locales", #"{"engine":"legacy"}"#, .supportedLocales),
        ("speech.availability", #"{"engine":"detector","companionEngine":"dictation","locale":"en-US"}"#, .availability),
        ("speech.asset_status", #"{"engine":"dictation","locale":"en-US"}"#, .assetStatus),
        ("speech.reserved_locales", "{}", .reservedLocales),
        ("speech.reserve_locale", #"{"locale":"en-US"}"#, .reserveLocale),
        ("speech.release_locale", #"{"locale":"en-US"}"#, .releaseLocale),
        ("speech.install_assets", #"{"engine":"dictation","locale":"en-US"}"#, .installAssets),
        ("speech.end_model_retention", "{}", .endModelRetention),
        ("speech.transcribe_file", #"{"engine":"legacy","locale":"en-US","audioBase64":"AA=="}"#, .transcribeFile),
        ("speech.detect_activity", #"{"companionEngine":"dictation","locale":"en-US","audioBase64":"AA=="}"#, .detectActivity),
        ("speech.stream_format", #"{"engine":"detector"}"#, .streamFormat),
        ("speech.transcribe_pcm", HanlinAppleSpeechHostBindingTests.pcm, .transcribePCM),
        ("speech.detect_activity_pcm", HanlinAppleSpeechHostBindingTests.detectorPCM, .detectActivityPCM)
    ])
    func knownHostOperationsBindOriginalNativeRequests(_ operationID: String, _ parameters: String,
                                                       _ expected: HanlinSpeechOperation) throws {
        // Decoding an explicit mutating operation is not executing that operation.
        let request = try HanlinAppleSpeechHostRequest.decode(operationID: operationID,
            parametersJSON: parameters, inputCount: 0)
        #expect(request.operation == expected)
    }

    @Test(arguments: ["transcribe_pcm", "speech.", "speech.unknown", "prefix.speech.stream_format",
                      "speechSynthesis.voices", "speech.stream_format.extra"])
    func unknownOrUnqualifiedOperationFailsBeforeJSON(_ operationID: String) {
        #expect(throws: HanlinSpeechOperationRequest.invalid("host_operation_required")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: operationID,
                parametersJSON: "not JSON", inputCount: 0)
        }
    }

    @Test(arguments: [
        #"{"operation":"transcribe_file"}"#,
        #"{"operation":"detect_activity_pcm"}"#,
        #"{"operation":"speech.stream_format"}"#,
        #"{"operation":"Stream_Format"}"#,
        #"{"operation":null}"#,
        #"{"operation":false}"#,
        #"{"operation":1}"#,
        #"{"operation":[]}"#
    ])
    func suppliedOperationMustExactlyMatchAuthorizedMethod(_ parameters: String) {
        #expect(throws: HanlinSpeechOperationRequest.invalid("host_operation_mismatch")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.stream_format",
                parametersJSON: parameters, inputCount: 0)
        }
    }

    @Test func matchingOperationIsAcceptedWithoutChangingNativeDefaults() throws {
        let request = try HanlinAppleSpeechHostRequest.decode(operationID: "speech.stream_format",
            parametersJSON: #"{"operation":"stream_format","engine":"detector"}"#, inputCount: 0)
        #expect(request.operation == .streamFormat && request.engine == .detector)
        #expect(request.locale == nil && request.pcmFormat == nil && request.companionEngine == nil)
        #expect(request.sensitivity == nil && request.modelRetention == nil && request.priority == nil)
    }

    @Test(arguments: [
        ("speech.stream_format", -1), ("speech.stream_format", 1),
        ("speech.stream_format", 2), ("speech.stream_format", Int.max),
        ("speech.transcribe_pcm", -1), ("speech.transcribe_pcm", 1),
        ("speech.transcribe_pcm", 2), ("speech.transcribe_pcm", Int.max),
        ("speech.detect_activity_pcm", -1), ("speech.detect_activity_pcm", 1),
        ("speech.detect_activity_pcm", 2), ("speech.detect_activity_pcm", Int.max),
        ("speech.transcribe_file", -1), ("speech.transcribe_file", 2),
        ("speech.detect_activity", 2), ("speech.install_assets", 1)
    ])
    func externalResourceCountsFailBeforeAnyParameterDecode(_ operationID: String, _ inputCount: Int) {
        #expect(throws: HanlinSpeechOperationRequest.invalid("host_resource_count_mismatch")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: operationID,
                parametersJSON: "not JSON", inputCount: inputCount)
        }
    }

    @Test(arguments: ["speech.stream_format", "speech.transcribe_pcm", "speech.detect_activity_pcm"])
    func knownPCMOperationsEnforceRawByteBoundBeforeJSON(_ operationID: String) {
        let excessive = String(repeating: " ", count: HanlinAppleSpeechStreamLimits.standard.maximumWireBytes + 1)
        #expect(throws: HanlinSpeechOperationRequest.invalid("pcm_wire_byte_limit_exceeded")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: operationID,
                parametersJSON: excessive, inputCount: 0)
        }
    }

    @Test func rawByteBoundUsesUTF8RatherThanCharacterCount() {
        let limit = HanlinAppleSpeechStreamLimits.standard.maximumWireBytes
        let excessive = String(repeating: "😀", count: limit / 4 + 1)
        #expect(excessive.count < limit && excessive.utf8.count > limit)
        #expect(throws: HanlinSpeechOperationRequest.invalid("pcm_wire_byte_limit_exceeded")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.stream_format",
                parametersJSON: excessive, inputCount: 0)
        }
    }

    @Test func canonicalInjectedOperationContributesToNativeWireBound() {
        let limit = HanlinAppleSpeechStreamLimits.standard.maximumWireBytes
        let prefix = #"{"engine":"detector","contextualStrings":[""#
        let suffix = #""]}"#
        let parameters = prefix + String(repeating: "x", count: limit - prefix.utf8.count - suffix.utf8.count) + suffix
        #expect(parameters.utf8.count == limit)
        #expect(throws: HanlinSpeechOperationRequest.invalid("pcm_wire_byte_limit_exceeded")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.stream_format",
                parametersJSON: parameters, inputCount: 0)
        }
    }

    @Test func legacyFileWireLargerThanPCMLimitKeepsOriginalAdmission() throws {
        let context = String(repeating: "x", count: HanlinAppleSpeechStreamLimits.standard.maximumWireBytes + 1)
        let parameters = #"{"engine":"legacy","locale":"he-IL","audioBase64":"AA==","contextualStrings":[""# + context + #""]}"#
        #expect(parameters.utf8.count > HanlinAppleSpeechStreamLimits.standard.maximumWireBytes)
        let request = try HanlinAppleSpeechHostRequest.decode(operationID: "speech.transcribe_file",
            parametersJSON: parameters, inputCount: 0)
        #expect(request.engine == .legacy && request.locale == "he-IL")
        #expect(request.audioBase64 == "AA==")
        #expect(request.contextualStrings?.first?.utf8.count == context.utf8.count)
        #expect(request.requiresOnDeviceRecognition == nil && request.addsPunctuation == nil)
    }

    @Test func externalAndInlineFileInputsRetainExclusiveOriginalContract() throws {
        let parameters = #"{"engine":"legacy","locale":"he-IL","addsPunctuation":false,"reportPartialResults":false}"#
        let external = try HanlinAppleSpeechHostRequest.decode(operationID: "speech.transcribe_file",
            parametersJSON: parameters, inputCount: 1)
        #expect(external.audioBase64 == nil && external.addsPunctuation == false && external.reportPartialResults == false)
        #expect(throws: HanlinSpeechOperationRequest.invalid("exactly_one_audio_input_required")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.transcribe_file",
                parametersJSON: parameters, inputCount: 0)
        }
        #expect(throws: HanlinSpeechOperationRequest.invalid("exactly_one_audio_input_required")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.transcribe_file",
                parametersJSON: #"{"engine":"legacy","locale":"en-US","audioBase64":"AA=="}"#, inputCount: 1)
        }
        let detector = try HanlinAppleSpeechHostRequest.decode(operationID: "speech.detect_activity",
            parametersJSON: #"{"companionEngine":"dictation","locale":"en-US"}"#, inputCount: 1)
        #expect(detector.effectiveEngine == .detector && detector.companionEngine == .dictation)
    }

    @Test func exactPCMFrameStringsAndExplicitFalseSurviveCanonicalCodec() throws {
        let parameters = String(Self.pcm.dropLast()) + #", "ignoresResourceLimits":false,"reportingOptions":[]}"#
        let request = try HanlinAppleSpeechHostRequest.decode(operationID: "speech.transcribe_pcm",
            parametersJSON: parameters, inputCount: 0)
        #expect(request.chunks?.map(\.framePosition) == ["9007199254740993", "9007199254740994"])
        #expect(request.pcmFormat?.commonFormat == .int16 && request.pcmFormat?.interleaved == true)
        #expect(request.ignoresResourceLimits == false && request.reportingOptions == [])
        #expect(request.priority == nil && request.modelRetention == nil)
    }

    @Test(arguments: ["[]", "null", "true", "12", #""text""#])
    func nonObjectParametersAreRejected(_ parameters: String) {
        #expect(throws: HanlinSpeechOperationRequest.invalid("host_parameters_object_required")) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.stream_format",
                parametersJSON: parameters, inputCount: 0)
        }
    }

    @Test(arguments: [
        #"{"engine":"detector","fileURL":"file:///tmp/not-issued.caf"}"#,
        #"{"engine":"detector","audioAttachment":"unissued"}"#,
        #"{"engine":"detector","grant":{"path":"/tmp/not-issued"}}"#,
        #"{"engine":"detector","audioBase64":"AA=="}"#,
        #"{"engine":"detector","pcmFormat":null}"#,
        #"{"engine":"legacy","locale":"en-US"}"#,
        "not JSON"
    ])
    func originalDecoderRejectsForgedAuthorityAndInvalidPCMParameters(_ parameters: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleSpeechHostRequest.decode(operationID: "speech.stream_format",
                parametersJSON: parameters, inputCount: 0)
        }
    }
}
