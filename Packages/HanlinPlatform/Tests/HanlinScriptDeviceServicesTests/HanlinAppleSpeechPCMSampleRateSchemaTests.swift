import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Speech PCM sample-rate request schemas")
struct HanlinAppleSpeechPCMSampleRateSchemaTests {
    @Test(arguments: [HanlinSpeechOperation.streamFormat, .transcribePCM, .detectActivityPCM])
    func requestSampleRateMatchesPublicAdmission(_ operation: HanlinSpeechOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "speech." + operation.rawValue))
        let schema = try descriptor.requestSchemaObject()
        let rules = try #require(schema["allOf"] as? [[String: Any]])
        let refinement = try #require(rules.first { rule in
            (rule["properties"] as? [String: Any])?["pcmFormat"] != nil
        })
        let properties = try #require(refinement["properties"] as? [String: Any])
        let format = try #require(properties["pcmFormat"] as? [String: Any])
        let formatProperties = try #require(format["properties"] as? [String: Any])
        let rate = try #require(formatProperties["sampleRate"] as? [String: Any])
        #expect(rate["type"] as? String == "integer")
        #expect(rate["minimum"] as? Int64 == 1)
        #expect(rate["maximum"] as? Int64 == Int64(Int32.max))

        let requestProperties = try #require(schema["properties"] as? [String: Any])
        let requestFormat = try #require(requestProperties["pcmFormat"] as? [String: Any])
        #expect(requestFormat["$ref"] as? String == "#/$defs/HanlinSoundPCMFormat")
        let required = try #require(schema["required"] as? [String])
        #expect(required.contains("pcmFormat") == operation.requiresPCM)
        let response = try #require(JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        for document in [schema, response] {
            let definitions = try #require(document["$defs"] as? [String: Any])
            let sharedFormat = try #require(definitions["HanlinSoundPCMFormat"] as? [String: Any])
            let sharedProperties = try #require(sharedFormat["properties"] as? [String: Any])
            let sharedRate = try #require(sharedProperties["sampleRate"] as? [String: Any])
            #expect(sharedRate["type"] as? String == "number")
            #expect(sharedRate["maximum"] == nil)
        }

        func decode(_ sampleRate: Double?) throws -> HanlinSpeechOperationRequest {
            var request = HanlinSpeechOperationRequest(operation: operation)
            request.locale = "en-US"
            if operation == .detectActivityPCM { request.companionEngine = .dictation }
            else { request.engine = .dictation }
            if let sampleRate { request.pcmFormat = .init(sampleRate: sampleRate, channelCount: 1) }
            if operation.requiresPCM {
                request.chunks = [.init(framePosition: 0, frameCount: 1, planes: [Data(repeating: 0, count: 4)])]
            }
            return try HanlinSpeechOperationRequest.decodePCM(String(decoding: JSONEncoder().encode(request), as: UTF8.self))
        }
        for invalidRate in [16_000.5, Double(Int32.max) + 1] {
            #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("speech_pcm_requires_integral_sample_rate_in_int32_range")) {
                try decode(invalidRate)
            }
        }
        for validRate in [1.0, Double(Int32.max)] {
            let decoded = try decode(validRate)
            #expect(decoded.pcmFormat?.sampleRate == validRate)
        }
        if operation == .streamFormat {
            let decoded = try decode(nil)
            #expect(decoded.pcmFormat == nil)
        }
    }
}
