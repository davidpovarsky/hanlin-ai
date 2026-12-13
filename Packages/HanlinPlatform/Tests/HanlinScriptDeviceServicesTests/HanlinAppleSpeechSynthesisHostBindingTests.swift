import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original speech synthesis Host admission")
struct HanlinAppleSpeechSynthesisHostBindingTests {
    @Test(arguments: [
        ("speechSynthesis.capabilities", "{}", HanlinSpeechSynthesisOperation.capabilities),
        ("speechSynthesis.voices", #"{"language":"he-IL"}"#, .voices),
        ("speechSynthesis.synthesize", #"{"text":"שלום 👋🏽","container":"wav"}"#, .synthesize)
    ])
    func hostOperationBindsTheOriginalNativeRequest(_ operation: String, _ parameters: String,
        _ expected: HanlinSpeechSynthesisOperation) throws {
        let request = try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: operation,
            parametersJSON: parameters, inputCount: 0)
        #expect(request.operation == expected)
        if expected == .voices { #expect(request.language == "he-IL") }
        if expected == .synthesize { #expect(request.text == "שלום 👋🏽" && request.container == .wav) }
    }

    @Test func omittedDefaultsAndExplicitZeroRemainDistinct() throws {
        let inherited = try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: "speechSynthesis.synthesize",
            parametersJSON: #"{"text":"Native defaults"}"#, inputCount: 0)
        #expect(inherited.rate == nil && inherited.volume == nil && inherited.pitchMultiplier == nil)
        #expect(inherited.outputMode == nil && inherited.effectiveOutputMode == .inline)
        #expect(inherited.container == nil && inherited.effectiveContainer == .caf)
        let explicit = try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: "speechSynthesis.synthesize",
            parametersJSON: #"{"text":"Explicit controls","rate":0,"volume":0,"pitchMultiplier":0.5,"outputMode":"file","container":"wav"}"#,
            inputCount: 0)
        #expect(explicit.rate == 0 && explicit.volume == 0 && explicit.pitchMultiplier == 0.5)
        #expect(explicit.effectiveOutputMode == .file && explicit.effectiveContainer == .wav)
    }

    @Test(arguments: [
        ("speechSynthesis.capabilities", #"{"outputMode":"file"}"#),
        ("speechSynthesis.voices", #"{"language":null}"#),
        ("speechSynthesis.synthesize", #"{"operation":"voices","text":"Hello"}"#),
        ("speechSynthesis.unknown", "{}"),
        ("speech.synthesize", #"{"text":"Hello"}"#),
        ("prefix.speechSynthesis.synthesize", #"{"text":"Hello"}"#),
        ("speechSynthesis.synthesize", "[]"),
        ("speechSynthesis.synthesize", "null"),
        ("speechSynthesis.synthesize", #"{"text":"  "}"#),
        ("speechSynthesis.synthesize", #"{"text":"Hello","outputURL":"/tmp/not-issued.wav"}"#),
        ("speechSynthesis.synthesize", #"{"text":"Hello","outputPath":"AppleOutputs/forged"}"#),
        ("speechSynthesis.synthesize", #"{"text":"Hello","personalVoiceGrant":"forged"}"#),
        ("speechSynthesis.synthesize", #"{"text":"Hello","language":"en-US","voiceIdentifier":"voice"}"#),
        ("speechSynthesis.synthesize", #"{"text":"Hello","maximumOutputBytes":-1}"#),
        ("speechSynthesis.synthesize", #"{"text":null}"#),
        ("speechSynthesis.synthesize", #"{"text":"Hello","dataBase64":"AQID"}"#)
    ])
    func rejectedContractsNeverCreateNativeOrFileAuthority(_ operation: String, _ parameters: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: operation,
                parametersJSON: parameters, inputCount: 0)
        }
    }

    @Test(arguments: [-1, 1, 2, Int.max])
    func everyUnrequestedResourceIsRejectedBeforeResolution(_ count: Int) {
        #expect(throws: (any Error).self) {
            try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: "speechSynthesis.synthesize",
                parametersJSON: #"{"text":"A no-input operation"}"#, inputCount: count)
        }
    }

    @Test func unicodeAndRequestByteBoundsUseTheOriginalContract() throws {
        let text = String(repeating: "😀", count: 5_000)
        let bytes = try JSONSerialization.data(withJSONObject: ["text": text])
        let request = try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: "speechSynthesis.synthesize",
            parametersJSON: String(decoding: bytes, as: UTF8.self), inputCount: 0)
        #expect(request.text == text)
        for value in [text + "😀", String(repeating: "x", count: 262_145)] {
            let excessive = try JSONSerialization.data(withJSONObject: ["text": value])
            #expect(throws: (any Error).self) {
                try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: "speechSynthesis.synthesize",
                    parametersJSON: String(decoding: excessive, as: UTF8.self), inputCount: 0)
            }
        }
    }
}
