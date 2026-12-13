import Foundation
import Testing
import HanlinScriptDeviceServices

struct HanlinAppleMediaAudioChannelOptionsSchemaTests {
    @Test(arguments: [HanlinMediaAudioConversionOperation.capabilities, .convertAudio])
    func channelOptionsSchemaMatchesPublicDecode(_ operation: HanlinMediaAudioConversionOperation) throws {
        let entry = try #require(HanlinAppleCapabilityCatalog.mediaAudioConversionOperations.first {
            $0.operationID == "media." + operation.rawValue
        })
        let schema = try entry.requestSchemaObject()
        let conflict = try #require(schema["not"] as? [String: Any])
        #expect(Set(conflict.keys) == ["required"])
        #expect(Set(conflict["required"] as? [String] ?? []) == ["channelMap", "downmix"])
        #expect(Set(schema["required"] as? [String] ?? []) == ["operation", "targetFormat", "container"])

        func wire(_ request: HanlinMediaAudioConversionRequest) throws -> String {
            String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        }
        var request = HanlinMediaAudioConversionRequest(operation: operation,
            targetFormat: .init(sampleRate: 44_100, channelCount: 2, commonFormat: .float32, interleaved: false),
            container: .wav)
        request.channelMap = [0, 1]
        request.downmix = false
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest(
            "media_audio_conversion_invalid_or_ambiguous_channel_map")) {
            try HanlinMediaAudioConversionRequest.decode(wire(request), externalInputCount: 1)
        }

        request.downmix = nil
        let mapped = try HanlinMediaAudioConversionRequest.decode(wire(request), externalInputCount: 1)
        #expect(mapped.channelMap == [0, 1] && mapped.downmix == nil)

        request.channelMap = nil
        let defaults = try HanlinMediaAudioConversionRequest.decode(wire(request), externalInputCount: 1)
        #expect(defaults.channelMap == nil && defaults.downmix == nil)

        request.downmix = false
        let unmapped = try HanlinMediaAudioConversionRequest.decode(wire(request), externalInputCount: 1)
        #expect(unmapped.channelMap == nil && unmapped.downmix == false)
    }
}
