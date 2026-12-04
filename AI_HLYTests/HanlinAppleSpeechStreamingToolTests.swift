import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
@Suite("Original Speech streaming Tool projection")
struct HanlinAppleSpeechStreamingToolTests {
    @Test
    func omittedAndModelSettingsPreserveOriginalParameters() throws {
        var parameters: HanlinObject<HanlinJSONValue> = [
            "locale": .string("he-IL"), "companionEngine": .string("transcriber"),
            "sensitivity": .string("low")
        ]
        let original = parameters
        try AppleNativeTool.applySpeechComposer(configuration: [
            "engine": .string("model"), "companionEngine": .string("model"),
            "locale": .string(""), "sensitivity": .string("model")
        ], operationID: "speech.detect_activity_pcm", parameters: &parameters)
        #expect(HanlinJSONValue.object(parameters) == .object(original))
    }

    @Test(arguments: ["speech.detect_activity", "speech.detect_activity_pcm"])
    func explicitCompanionKeepsDetectorIdentity(operationID: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applySpeechComposer(configuration: [
            "companionEngine": .string("dictation"), "locale": .string("en-US"),
            "engine": .string("legacy"), "sensitivity": .string("high")
        ], operationID: operationID, parameters: &parameters)
        #expect(parameters["companionEngine"] == .string("dictation"))
        #expect(parameters["locale"] == .string("en-US"))
        #expect(parameters["sensitivity"] == .string("high"))
        // Activity operations identify the detector without an engine override.
        #expect(parameters["engine"] == nil)
        #expect(parameters["operation"] == nil)
    }

    @Test(arguments: ["speech.availability", "speech.stream_format"])
    func discoveryUsesExplicitDetectorAndCompanion(operationID: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["locale": .string("he-IL")]
        try AppleNativeTool.applySpeechComposer(configuration: [
            "engine": .string("detector"), "companionEngine": .string("transcriber"),
            "locale": .string("en-US")
        ], operationID: operationID, parameters: &parameters)
        #expect(parameters["engine"] == .string("detector"))
        #expect(parameters["companionEngine"] == .string("transcriber"))
        #expect(parameters["locale"] == .string("en-US"))
    }

    @Test(arguments: [false, true], ["speech.transcribe_file", "speech.transcribe_pcm"])
    func modernPartialChoiceChangesOnlyNativeVolatileOption(partial: Bool, operationID: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = [
            "engine": .string("dictation"), "locale": .string("en-US"),
            "reportingOptions": .array([.string("alternativeTranscriptions"), .string("volatileResults")]),
            "modelRetention": .string("processLifetime")
        ]
        try AppleNativeTool.applySpeechComposer(configuration: ["reportPartialResults": .bool(partial)],
            operationID: operationID, parameters: &parameters)
        let expected: [HanlinJSONValue] = partial
            ? [.string("alternativeTranscriptions"), .string("volatileResults")]
            : [.string("alternativeTranscriptions")]
        #expect(parameters["reportingOptions"] == .array(expected))
        #expect(parameters["reportPartialResults"] == nil)
        #expect(parameters["modelRetention"] == .string("processLifetime"))
        #expect(parameters["locale"] == .string("en-US"))
    }

    @Test(arguments: [false, true])
    func legacyFileOptionsKeepTheirOriginalNativeKeys(enabled: Bool) throws {
        var parameters: HanlinObject<HanlinJSONValue> = [
            "engine": .string("legacy"), "locale": .string("en-US")
        ]
        try AppleNativeTool.applySpeechComposer(configuration: [
            "requiresOnDeviceRecognition": .bool(enabled), "reportPartialResults": .bool(enabled)
        ], operationID: "speech.transcribe_file", parameters: &parameters)
        #expect(parameters["requiresOnDeviceRecognition"] == .bool(enabled))
        #expect(parameters["reportPartialResults"] == .bool(enabled))
        #expect(parameters["reportingOptions"] == nil)
    }

    @Test(arguments: ["speech.stream_format", "speech.transcribe_pcm"])
    func legacyCannotReplaceTheNativePCMEngine(operationID: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["engine": .string("dictation"), "locale": .string("en-US")]
        let original = parameters
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applySpeechComposer(configuration: ["engine": .string("legacy")],
                operationID: operationID, parameters: &parameters)
        }
        #expect(HanlinJSONValue.object(parameters) == .object(original))
    }

    @Test(arguments: ["legacy", "detector", "automatic"])
    func invalidCompanionNeverPartiallyChangesTheRequest(companion: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["locale": .string("he-IL"), "sensitivity": .string("low")]
        let original = parameters
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applySpeechComposer(configuration: [
                "locale": .string("en-US"), "companionEngine": .string(companion)
            ], operationID: "speech.detect_activity_pcm", parameters: &parameters)
        }
        #expect(HanlinJSONValue.object(parameters) == .object(original))
    }

    @Test
    func malformedExistingReportingOptionsRejectTransactionally() throws {
        var parameters: HanlinObject<HanlinJSONValue> = [
            "engine": .string("dictation"), "locale": .string("he-IL"), "reportingOptions": .string("invalid")
        ]
        let original = parameters
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applySpeechComposer(configuration: [
                "locale": .string("en-US"), "reportPartialResults": .bool(true)
            ], operationID: "speech.transcribe_pcm", parameters: &parameters)
        }
        #expect(HanlinJSONValue.object(parameters) == .object(original))
    }

    @Test
    func unrelatedOperationsDoNotAcquireCompanionOrCaptureSettings() throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applySpeechComposer(configuration: [
            "companionEngine": .string("dictation"), "locale": .string("en-US"),
            "reportPartialResults": .bool(true), "requiresOnDeviceRecognition": .bool(false)
        ], operationID: "speech.reserved_locales", parameters: &parameters)
        #expect(parameters.isEmpty)
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applySpeechComposer(configuration: [:],
                operationID: "sound_analysis.analyze_pcm", parameters: &parameters)
        }
    }

    @Test
    func missingNativeFormatIsNeverInventedForWildcardDiscovery() {
        var result = HanlinSpeechOperationResult(operation: .streamFormat)
        result.requiresPCMFormatPreference = true
        result.requiresCompanionTranscriber = true
        #expect(AppleNativeTool.speechStreamingDetailBlocks(result).isEmpty)
        result.streamingLimits = .standard
        let blocks = AppleNativeTool.speechStreamingDetailBlocks(result)
        #expect(blocks.count == 1)
        #expect(blocks.first?.keyValues.count == 7)
        #expect(result.pcmFormat == nil)
    }

    @Test(arguments: [HanlinSoundPCMCommonFormat.float32, .int16])
    func actualFormatAndEveryReportedLimitArePresentedWithoutMutation(commonFormat: HanlinSoundPCMCommonFormat) throws {
        var result = HanlinSpeechOperationResult(operation: .streamFormat)
        result.pcmFormat = .init(sampleRate: 16_000, channelCount: 1,
            commonFormat: commonFormat, interleaved: commonFormat == .int16)
        result.streamingLimits = .standard
        result.inputStartFrame = "9007199254740993"
        let before = try HanlinAppleJSONValueTransport.encodedDTOData(result)
        let blocks = AppleNativeTool.speechStreamingDetailBlocks(result)
        #expect(blocks.count == 2)
        #expect(Array(blocks[0].keyValues.map(\.value).prefix(3)) == ["16000.0 Hz", "1", commonFormat.rawValue])
        #expect(blocks[1].keyValues.map(\.value) == [
            "25165824 B", "16777216 B", "262144 B", "2048", "65536 B", "4096", "4194304 B"
        ])
        #expect(blocks.allSatisfy { $0.actions.isEmpty && $0.items.isEmpty })
        #expect(try HanlinAppleJSONValueTransport.encodedDTOData(result) == before)
    }
}
