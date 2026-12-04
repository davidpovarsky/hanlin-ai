import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(AVFoundation) && canImport(Darwin)
@preconcurrency import AVFoundation
import AudioToolbox
import CryptoKit
#endif

@Suite(.serialized)
struct HanlinAppleMediaAudioConversionTests {
    private func request(_ operation: HanlinMediaAudioConversionOperation = .convertAudio,
                         format: HanlinSoundPCMCommonFormat = .float32,
                         rate: Double = 44_100, channels: Int = 2,
                         container: HanlinMediaAudioContainer = .wav,
                         interleaved: Bool = false) -> HanlinMediaAudioConversionRequest {
        .init(operation: operation, targetFormat: .init(sampleRate: rate, channelCount: channels,
            commonFormat: format, interleaved: interleaved), container: container)
    }

    private func invalidCode(_ error: any Error) -> String? {
        guard let value = error as? HanlinAppleDeviceServiceError,
              case .invalidRequest(let code) = value else { return nil }
        return code
    }

    @Test(arguments: ["unknown", "null", "targetUnknown", "targetNull", "path", "policy", "capOutput", "missingTarget"])
    func strictEnvelopeRejectsInvalidFields(_ kind: String) throws {
        var value = request(kind == "capOutput" ? .capabilities : .convertAudio)
        value.inputBase64 = ["AA=="]
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
        switch kind {
        case "unknown": json["unrecognized"] = true
        case "null": json["dither"] = NSNull()
        case "targetUnknown", "targetNull":
            var target = try #require(json["targetFormat"] as? [String: Any])
            if kind == "targetUnknown" { target["madeUp"] = 1 }
            else { target["sampleRate"] = NSNull() }
            json["targetFormat"] = target
        case "path": json["fileURL"] = "/not-an-authorized-resource"
        case "policy": json["maximumFileOutputByteCount"] = Int.max
        case "capOutput": json["outputMode"] = "file"
        default: json.removeValue(forKey: "targetFormat")
        }
        let text = String(decoding: try JSONSerialization.data(withJSONObject: json), as: UTF8.self)
        #expect(throws: (any Error).self) { try HanlinMediaAudioConversionRequest.decode(text) }
    }

    @Test(arguments: ["zeroRate", "lowRate", "highRate", "nanRate", "infiniteRate", "zeroChannels", "tooManyChannels"])
    func targetCoordinatesAreBoundedBeforeEncoding(_ kind: String) throws {
        var value = request()
        switch kind {
        case "zeroRate": value.targetFormat.sampleRate = 0
        case "lowRate": value.targetFormat.sampleRate = 7_999
        case "highRate": value.targetFormat.sampleRate = 384_001
        case "nanRate": value.targetFormat.sampleRate = .nan
        case "infiniteRate": value.targetFormat.sampleRate = .infinity
        case "zeroChannels": value.targetFormat.channelCount = 0
        default: value.targetFormat.channelCount = 33
        }
        do { try value.validate(externalInputCount: 1); Issue.record("Invalid target was admitted") }
        catch { #expect(invalidCode(error) == "media_audio_conversion_format_outside_service_bounds") }
    }

    @Test(arguments: ["mapCount", "mapNegative", "mapLarge", "mapAndDownmix", "multipleInputs", "bothInputs", "capOutput"])
    func typedOptionsPreserveExplicitSemantics(_ kind: String) throws {
        var value = request(kind == "capOutput" ? .capabilities : .convertAudio)
        var count = 1
        switch kind {
        case "mapCount": value.channelMap = [0]
        case "mapNegative": value.channelMap = [0, -2]
        case "mapLarge": value.channelMap = [0, 32]
        case "mapAndDownmix": value.channelMap = [0, 1]; value.downmix = false
        case "multipleInputs": count = 2
        case "bothInputs": value.inputBase64 = ["AA=="]
        default: value.outputMode = .file
        }
        #expect(throws: HanlinAppleDeviceServiceError.self) { try value.validate(externalInputCount: count) }
    }

    @Test
    func wireAndTypedInlineLimitsUseOriginalMediaPolicy() throws {
        let budget = HanlinAppleMediaInputBudget(maximumInlineInputByteCount: 3,
            maximumTotalInlineInputByteCount: 3, maximumFileInputByteCount: 3,
            maximumTotalSnapshotByteCount: 3, maximumInputCount: 1, maximumRequestOverheadByteCount: 256)
        do {
            _ = try HanlinMediaAudioConversionRequest.decode(String(repeating: " ", count: 257), externalInputCount: 1, inputBudget: budget)
            Issue.record("Oversized wire reached JSON decoding")
        } catch { #expect(invalidCode(error) == "media_request_byte_limit_exceeded") }
        var value = request(); value.inputBase64 = [Data([1, 2, 3]).base64EncodedString()]
        try value.validate(inputBudget: budget)
        value.inputBase64 = [Data([1, 2, 3, 4]).base64EncodedString()]
        do { try value.validate(inputBudget: budget); Issue.record("Oversized typed inline value was admitted") }
        catch { #expect(invalidCode(error) == "media_inline_input_byte_limit_exceeded") }
        let invalid = HanlinAppleMediaInputBudget(maximumInlineInputByteCount: 0)
        #expect(throws: HanlinAppleDeviceServiceError.self) {
            try HanlinMediaAudioConversionRequest.decode("{}", externalInputCount: 1, inputBudget: invalid)
        }
    }

    @Test(arguments: ["fileBytes", "inlineBytes", "inputFrames", "outputFrames", "duration", "timeout", "buffer"])
    func trustedLimitsRejectUnrepresentablePolicies(_ kind: String) throws {
        let limits = HanlinMediaAudioConversionLimits(maximumFileOutputByteCount: kind == "fileBytes" ? 0 : 1024,
            maximumInlineOutputByteCount: kind == "inlineBytes" ? 0 : 1024,
            maximumInputFrameCount: kind == "inputFrames" ? 0 : 100,
            maximumOutputFrameCount: kind == "outputFrames" ? 0 : 100,
            maximumDurationSeconds: kind == "duration" ? .nan : 1,
            timeoutSeconds: kind == "timeout" ? .infinity : 1,
            bufferFrameCount: kind == "buffer" ? 65_537 : 16)
        #expect(throws: HanlinAppleDeviceServiceError.self) { try limits.validate() }
    }

    @Test
    func newDescriptorsComposeWithOriginalMediaAndEmitNativeTypes() throws {
        let entries = HanlinAppleCapabilityCatalog.mediaAudioConversionOperations
        #expect(Set(entries.map(\.operationID)) == ["media.audio_conversion_capabilities", "media.convert_audio"])
        for entry in entries {
            let operation = try #require(HanlinMediaAudioConversionOperation(rawValue: String(entry.operationID.dropFirst(6))))
            let schema = try entry.requestSchemaObject()
            #expect(Set((schema["properties"] as? [String: Any] ?? [:]).keys) == operation.requestKeys)
            #expect(Set(schema["required"] as? [String] ?? []) == ["operation", "targetFormat", "container"])
            #expect(entry.mayRequestSystemPermission == false)
        }
        _ = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: HanlinAppleCapabilityCatalog.mediaOperations + entries)
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
        #expect(declarations.contains("HanlinMediaAudioConversionReceipt"))
        #expect(declarations.contains("\"verifiedFileFrameCount\": string"))
        #expect(!declarations.contains("presetName"))
        try artifact("audio-conversion.d.ts", data: Data(declarations.utf8))
        try artifact("descriptors.json", data: JSONEncoder().encode(entries))
        var value = request(); value.inputBase64 = ["AA=="]
        try artifact("request.json", data: JSONEncoder().encode(value))
    }

    private func artifact(_ name: String, data: Data) throws {
        guard let path = ProcessInfo.processInfo.environment["HANLIN_AUDIO_CONVERSION_ARTIFACT_DIR"] else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileNoSuchFile)
        }
        try data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
    }

    #if canImport(AVFoundation) && canImport(Darwin)
    private func root() throws -> URL {
        let value = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-audio-conversion-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: value, withIntermediateDirectories: false)
        return value
    }

    private func source(_ root: URL, frames: Int = 4_410, rate: Double = 44_100,
                        values: [Float] = [0.25, -0.5], multichannel: Bool = false) throws -> URL {
        let url = root.appendingPathComponent(multichannel ? "source.caf" : "source.wav")
        let format: AVAudioFormat
        if multichannel {
            let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_MPEG_5_1_A))
            format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, interleaved: false, channelLayout: layout)
        } else {
            format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                channels: AVAudioChannelCount(values.count), interleaved: false))
        }
        var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        defer { file.close() }
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frames)))
        buffer.frameLength = AVAudioFrameCount(frames)
        let planes = try #require(buffer.floatChannelData)
        for channel in 0..<Int(format.channelCount) {
            for frame in 0..<frames { planes[channel][frame * buffer.stride] = values[channel % values.count] }
        }
        try file.write(from: buffer)
        file.close()
        return url
    }

    private func digest(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    private func samples(_ url: URL) throws -> [[Float]] {
        let file = try AVAudioFile(forReading: url); defer { file.close() }
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer, frameCount: AVAudioFrameCount(file.length))
        let values = try #require(buffer.floatChannelData)
        return (0..<Int(buffer.format.channelCount)).map { channel in
            (0..<Int(buffer.frameLength)).map { values[channel][$0 * buffer.stride] }
        }
    }

    private func assertOnlySource(_ directory: URL, _ source: URL) throws {
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: directory.path)) == [source.lastPathComponent])
    }

    @Test
    func capabilityProbeUsesActualConverterWithoutPublishingAFile() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), before = try digest(input)
        var value = request(.capabilities, format: .int16, rate: 48_000)
        value.channelMap = [1, 0]; value.dither = true; value.quality = .maximum; value.algorithm = .mastering
        let result = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)])
        #expect(result.capabilities.converterAvailable)
        #expect(!result.capabilities.fileWriterVerified && result.receipt == nil)
        #expect(result.capabilities.targetProcessingFormat.sampleRate == 48_000)
        #expect(result.capabilities.targetProcessingFormat.commonFormat == .int16)
        #expect(result.capabilities.converterSettings?.channelMap == [1, 0])
        #expect(result.capabilities.converterSettings?.dither == true)
        #expect(result.capabilities.converterSettings?.sampleRateConverterQuality == AVAudioQuality.max.rawValue)
        #expect(result.capabilities.converterSettings?.sampleRateConverterAlgorithm == AVSampleRateConverterAlgorithm_Mastering)
        #expect(try digest(input) == before)
        try assertOnlySource(directory, input)
        try artifact("capabilities-native.json", data: JSONEncoder().encode(result))
    }

    @Test(arguments: HanlinMediaAudioContainer.allCases,
          [HanlinSoundPCMCommonFormat.float32, .int16, .int32])
    func nativePCMContainerAndFormatRoundTrip(_ container: HanlinMediaAudioContainer,
                                            _ format: HanlinSoundPCMCommonFormat) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), before = try digest(input)
        let output = directory.appendingPathComponent("converted." + container.rawValue)
        let value = request(format: format, container: container, interleaved: container == .caf)
        let result = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output)
        let receipt = try #require(result.receipt)
        #expect(receipt.committed && receipt.data == nil && result.capabilities.fileWriterVerified)
        #expect(receipt.outputFramesWritten == "4410" && receipt.inputFramesRead == "4410")
        #expect(receipt.verifiedFileFrameCount == receipt.outputFramesWritten)
        #expect(receipt.fileFormat.bitsPerChannel == UInt32(format.bytesPerSample * 8))
        #expect(receipt.fileFormat.interleaved)
        #expect(receipt.processingFormat.commonFormat == format)
        #expect(receipt.processingFormat.interleaved == value.targetFormat.interleaved)
        #expect(try digest(output) == receipt.sha256 && digest(input) == before)
        #expect(receipt.byteCount == String(try Data(contentsOf: output).count))
        let values = try samples(output)
        #expect(abs(values[0][2_000] - 0.25) < 0.0001)
        #expect(abs(values[1][2_000] + 0.5) < 0.0001)
        try artifact("native-" + container.rawValue + "-" + format.rawValue + ".json", data: JSONEncoder().encode(result))
    }

    @Test(arguments: [16_000.0, 48_000.0])
    func explicitResamplingAndChannelSelectionPreserveActualSamples(_ rate: Double) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), output = directory.appendingPathComponent("converted.wav")
        var value = request(format: .int16, rate: rate, channels: 1)
        value.channelMap = [1]
        let result = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output)
        let receipt = try #require(result.receipt), frames = try #require(Int(receipt.verifiedFileFrameCount))
        #expect(abs(Double(frames) - rate / 10) <= 2)
        #expect(receipt.fileFormat.sampleRate == rate && receipt.fileFormat.channelCount == 1)
        #expect(abs(try samples(output)[0][frames / 2] + 0.5) < 0.001)
        #expect(abs((receipt.duration.seconds ?? -1) - Double(frames) / rate) < 0.0000001)
    }

    @Test(arguments: [[1, 0], [0, -1]])
    func explicitChannelMapAndSilenceAreNative(_ map: [Int]) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), output = directory.appendingPathComponent("mapped.wav")
        var value = request(); value.channelMap = map
        _ = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output)
        let values = try samples(output)
        #expect(abs(values[0][1_000] - (map[0] == 1 ? -0.5 : 0.25)) < 0.00001)
        #expect(abs(values[1][1_000] - (map[1] == -1 ? 0 : 0.25)) < 0.00001)
    }

    @Test
    func explicitDownmixUsesOriginalNativeOption() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory, values: [0.25, 0.25]), output = directory.appendingPathComponent("mono.caf")
        var value = request(channels: 1, container: .caf); value.downmix = true
        let result = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output)
        #expect(result.capabilities.converterSettings?.downmix == true)
        #expect(result.receipt?.fileFormat.channelCount == 1)
        #expect(abs(try samples(output)[0][1_000]) > 0.1)
    }

    @Test(arguments: ["sourceIndex", "unspecifiedRemap", "changedMultichannel"])
    func actualSourceChannelAdmissionPrecedesConverter(_ kind: String) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory)
        var value = request(.capabilities, channels: kind == "sourceIndex" ? 2 : (kind == "unspecifiedRemap" ? 1 : 6))
        if kind == "sourceIndex" { value.channelMap = [2, 0] }
        if kind == "changedMultichannel" { value.downmix = true }
        do {
            _ = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)])
            Issue.record("Invalid native channel mapping was admitted")
        } catch {
            let reason = kind == "sourceIndex" ? "channel_map_source_out_of_range" :
                (kind == "unspecifiedRemap" ? "channel_count_change_requires_map_or_downmix" : "multichannel_requires_original_layout_and_count")
            #expect(invalidCode(error) == "media_audio_conversion_" + reason)
        }
        try assertOnlySource(directory, input)
    }

    @Test
    func originalMultichannelLayoutIsRetained() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory, values: [0.1, 0.2, 0.3, 0.4, 0.5, 0.6], multichannel: true)
        let output = directory.appendingPathComponent("six.caf")
        let result = try await HanlinAppleMediaService().executeAudioConversion(request(channels: 6, container: .caf),
            inputs: [.fileURL(input)], outputURL: output)
        #expect(result.capabilities.inputProcessingFormat.channelLayoutTag != nil)
        #expect(result.capabilities.targetProcessingFormat.channelLayoutTag == result.capabilities.inputProcessingFormat.channelLayoutTag)
        #expect(result.receipt?.fileFormat.channelCount == 6)
        let values = try samples(output)
        #expect(abs(values[5][1_000] - 0.6) < 0.00001)
    }

    @Test(arguments: HanlinMediaAudioContainer.allCases)
    func nativeFloat64PrecisionLossIsRejectedWithoutPublication(_ container: HanlinMediaAudioContainer) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), before = try digest(input)
        let output = directory.appendingPathComponent("not-published." + container.rawValue)
        let target = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat64, sampleRate: 44_100,
            channels: 2, interleaved: container == .caf))
        var settings = target.settings
        settings[AVAudioFileTypeKey] = container == .wav ? kAudioFileWAVEType : kAudioFileCAFType
        settings[AVLinearPCMIsNonInterleaved] = false; settings[AVLinearPCMIsBigEndianKey] = false
        let diagnosticURL = directory.appendingPathComponent("native-writer." + container.rawValue)
        let native = try AVAudioFile(forWriting: diagnosticURL, settings: settings,
            commonFormat: .pcmFormatFloat64, interleaved: container == .caf)
        let requestedBits = target.streamDescription.pointee.mBitsPerChannel
        let processingBits = native.processingFormat.streamDescription.pointee.mBitsPerChannel
        let storedBits = native.fileFormat.streamDescription.pointee.mBitsPerChannel
        #expect(requestedBits == 64 && processingBits == 64 && storedBits == 32)
        native.close(); try FileManager.default.removeItem(at: diagnosticURL)
        do {
            _ = try await HanlinAppleMediaService().executeAudioConversion(request(format: .float64,
                container: container, interleaved: container == .caf), inputs: [.fileURL(input)], outputURL: output)
            Issue.record("Native Float64 request published a silently downgraded file")
        } catch { #expect(invalidCode(error) == "media_audio_conversion_native_writer_changed_requested_format") }
        #expect(try digest(input) == before)
        try assertOnlySource(directory, input)
        try artifact("native-" + container.rawValue + "-float64-rejected.json", data: JSONSerialization.data(withJSONObject: [
            "container": container.rawValue, "requestedBits": requestedBits, "processingBits": processingBits,
            "nativeStoredBits": storedBits, "committed": false,
            "errorCode": "media_audio_conversion_native_writer_changed_requested_format"
        ], options: [.sortedKeys]))
    }

    @Test(arguments: ["data", "base64"])
    func nativeCAFDataAndInlinePreserveLayout(_ sourceKind: String) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory, frames: 127, values: [0.1, 0.2, 0.3, 0.4, 0.5, 0.6], multichannel: true)
        let bytes = try Data(contentsOf: input), before = try digest(input)
        let output = directory.appendingPathComponent("converted.caf")
        var value = request(channels: 6, container: .caf)
        if sourceKind == "base64" { value.inputBase64 = [bytes.base64EncodedString()] }
        let result = try await HanlinAppleMediaService().executeAudioConversion(value,
            inputs: sourceKind == "data" ? [.data(bytes)] : [], outputURL: output)
        let receipt = try #require(result.receipt)
        #expect(receipt.committed && receipt.verifiedFileFrameCount == "127")
        #expect(receipt.contentType == "audio/x-caf")
        #expect(result.capabilities.inputProcessingFormat.channelLayoutTag != nil)
        #expect(result.capabilities.targetProcessingFormat.channelLayoutTag == result.capabilities.inputProcessingFormat.channelLayoutTag)
        #expect(abs(try samples(output)[5][63] - 0.6) < 0.00001)
        #expect(try digest(input) == before && digest(output) == receipt.sha256)
        try artifact("native-caf-" + sourceKind + ".json", data: JSONEncoder().encode(result))
    }

    @Test(arguments: ["malformed", "empty"])
    func nativeCAFErrorsDoNotBypassRestrictedAdmission(_ kind: String) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("source.caf")
        if kind == "malformed" {
            try (Data("caff".utf8) + Data(repeating: 0, count: 32)).write(to: input)
        } else {
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
            var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
            let empty = try AVAudioFile(forWriting: input, settings: settings,
                commonFormat: .pcmFormatFloat32, interleaved: false)
            empty.close()
        }
        let before = try digest(input)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleMediaService().executeAudioConversion(request(), inputs: [.fileURL(input)],
                outputURL: directory.appendingPathComponent("not-published.wav"))
        }
        #expect(try digest(input) == before)
        try assertOnlySource(directory, input)
    }

    @Test
    func originalInt32SourcePrecisionSurvivesNativeConversion() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("source.wav"), output = directory.appendingPathComponent("exact.caf")
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt32, sampleRate: 48_000, channels: 2, interleaved: false))
        var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
        let file = try AVAudioFile(forWriting: input, settings: settings, commonFormat: .pcmFormatInt32, interleaved: false)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 127))
        buffer.frameLength = 127
        let values = try #require(buffer.int32ChannelData)
        for frame in 0..<127 {
            values[0][frame] = 0x12345679 + Int32(frame)
            values[1][frame] = -0x23456781 - Int32(frame)
        }
        try file.write(from: buffer); file.close()
        let before = try digest(input)
        let result = try await HanlinAppleMediaService().executeAudioConversion(
            request(format: .int32, rate: 48_000, container: .caf), inputs: [.fileURL(input)], outputURL: output)
        #expect(result.capabilities.inputProcessingFormat.commonFormat == .int32)
        let native = try AVAudioFile(forReading: output, commonFormat: .pcmFormatInt32, interleaved: false)
        defer { native.close() }
        let received = try #require(AVAudioPCMBuffer(pcmFormat: native.processingFormat, frameCapacity: 127))
        try native.read(into: received, frameCount: 127)
        let exact = try #require(received.int32ChannelData)
        #expect(received.frameLength == 127)
        for frame in 0..<127 {
            #expect(exact[0][frame] == 0x12345679 + Int32(frame))
            #expect(exact[1][frame] == -0x23456781 - Int32(frame))
        }
        #expect(try digest(input) == before)
    }

    @Test
    func inlineResultContainsActualVerifiedFileBytes() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory)
        var value = request(format: .int16, container: .caf); value.outputMode = .inline
        value.inputBase64 = [try Data(contentsOf: input).base64EncodedString()]
        let result = try await HanlinAppleMediaService().executeAudioConversion(value)
        let receipt = try #require(result.receipt), data = try #require(receipt.data)
        #expect(!receipt.committed && receipt.outputMode == .inline)
        #expect(receipt.byteCount == String(data.count))
        #expect(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == receipt.sha256)
        let decoded = directory.appendingPathComponent("verified.caf"); try data.write(to: decoded)
        #expect(try samples(decoded)[0].count == 4_410)
        try artifact("native-inline.json", data: JSONEncoder().encode(result))
    }

    @Test(arguments: ["file", "data", "base64"])
    func originalInputBudgetRejectsActualBytesBeforeNativeConversion(_ sourceKind: String) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), data = try Data(contentsOf: input), before = try digest(input)
        let maximum = data.count - 1
        let budget = HanlinAppleMediaInputBudget(maximumInlineInputByteCount: maximum,
            maximumTotalInlineInputByteCount: maximum, maximumFileInputByteCount: maximum,
            maximumTotalSnapshotByteCount: maximum, maximumInputCount: 1)
        var value = request(); var inputs: [HanlinAppleResourceInput] = []
        switch sourceKind { case "file": inputs = [.fileURL(input)]; case "data": inputs = [.data(data)]
        default: value.inputBase64 = [data.base64EncodedString()] }
        do {
            _ = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: inputs,
                outputURL: directory.appendingPathComponent("not-published.wav"), inputBudget: budget, limits: .standard)
            Issue.record("Oversized input was converted")
        } catch {
            #expect(invalidCode(error) == (sourceKind == "file" ? "apple_resource_byte_limit_exceeded" : "media_inline_input_byte_limit_exceeded"))
        }
        #expect(try digest(input) == before)
        try assertOnlySource(directory, input)
    }

    @Test(arguments: ["inputFrames", "outputFrames", "fileBytes", "inlineBytes", "duration"])
    func conversionLimitsRemoveOwnedStaging(_ kind: String) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), before = try digest(input)
        var value = request()
        if kind == "inlineBytes" { value.outputMode = .inline }
        let limits = HanlinMediaAudioConversionLimits(maximumFileOutputByteCount: kind == "fileBytes" ? 1 : 1_000_000,
            maximumInlineOutputByteCount: kind == "inlineBytes" ? 1 : 1_000_000,
            maximumInputFrameCount: kind == "inputFrames" ? 1 : 100_000,
            maximumOutputFrameCount: kind == "outputFrames" ? 1 : 100_000,
            maximumDurationSeconds: kind == "duration" ? 0.001 : 10, bufferFrameCount: 127)
        do {
            _ = try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)],
                outputURL: kind == "inlineBytes" ? nil : directory.appendingPathComponent("not-published.wav"),
                inputBudget: .standard, limits: limits)
            Issue.record("Resource limit did not stop conversion")
        } catch { #expect(invalidCode(error)?.hasPrefix("media_audio_conversion_") == true) }
        #expect(try digest(input) == before)
        try assertOnlySource(directory, input)
    }

    @Test(arguments: [0, -1])
    func nativeOutputByteBoundaryIsInclusive(_ delta: Int) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory, frames: 127)
        let baseline = directory.appendingPathComponent("baseline.wav"), output = directory.appendingPathComponent("bounded.wav")
        let value = request(format: .int16)
        let service = HanlinAppleMediaService()
        let initial = try await service.executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: baseline)
        let initialReceipt = try #require(initial.receipt)
        let bytes = try #require(Int(initialReceipt.byteCount))
        do {
            let result = try await service.executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output,
                inputBudget: .standard, limits: .init(maximumFileOutputByteCount: bytes + delta, bufferFrameCount: 31))
            #expect(delta == 0 && result.receipt?.committed == true)
            #expect(result.receipt?.byteCount == String(bytes))
        } catch {
            #expect(delta == -1 && invalidCode(error) == "media_audio_conversion_output_byte_limit_exceeded")
            #expect(!FileManager.default.fileExists(atPath: output.path))
        }
        #expect(!((try FileManager.default.contentsOfDirectory(atPath: directory.path)).contains { $0.hasPrefix(".hanlin-apple-output-") }))
    }

    @Test
    func existingDestinationAndSourceRemainUnchanged() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), before = try digest(input), output = directory.appendingPathComponent("existing.wav")
        let existing = Data("existing caller-owned bytes".utf8); try existing.write(to: output)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleMediaService().executeAudioConversion(request(), inputs: [.fileURL(input)], outputURL: output)
        }
        #expect(try Data(contentsOf: output) == existing && digest(input) == before)
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: directory.path)) == [input.lastPathComponent, output.lastPathComponent])
    }

    @Test
    func cancelledTaskRejectsBeforeResourceAccess() async throws {
        let value = request()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMediaService().executeAudioConversion(value,
                inputs: [.fileURL(URL(string: "https://example.invalid/audio.wav")!)],
                outputURL: URL(fileURLWithPath: "/not-an-authorized-output.wav"))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test
    func nonFileResourceIsRejectedWithoutOpeningNetwork() async throws {
        var value = request(); value.outputMode = .inline
        do {
            _ = try await HanlinAppleMediaService().executeAudioConversion(value,
                inputs: [.fileURL(URL(string: "https://example.invalid/audio.wav")!)])
            Issue.record("Remote URL was admitted")
        } catch { #expect(invalidCode(error) == "apple_resource_requires_authorized_file_url") }
    }

    @Test(arguments: ["converting_audio", "audio_ready_to_commit"])
    func cancellationBeforePublicationRemovesStaging(_ stage: String) async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), before = try digest(input), output = directory.appendingPathComponent("not-published.wav")
        let value = request()
        let task = Task {
            try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output,
                inputBudget: .standard, limits: .init(bufferFrameCount: 127)) { event in
                    if event.stage == stage { withUnsafeCurrentTask { $0?.cancel() } }
                }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try digest(input) == before)
        try assertOnlySource(directory, input)
    }

    @Test
    func lateCancellationRetainsActualCommittedReceipt() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory), output = directory.appendingPathComponent("committed.wav"), value = request()
        let task = Task {
            try await HanlinAppleMediaService().executeAudioConversion(value, inputs: [.fileURL(input)], outputURL: output) { event in
                if event.stage == "completed" { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let result = try await task.value
        #expect(task.isCancelled && result.receipt?.committed == true)
        #expect(try digest(output) == result.receipt?.sha256)
    }

    @Test
    func lateInlineCancellationThrowsWithoutReturningPayload() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory)
        var value = request(); value.outputMode = .inline
        let frozen = value
        let task = Task {
            try await HanlinAppleMediaService().executeAudioConversion(frozen, inputs: [.fileURL(input)]) { event in
                if event.stage == "completed" { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(task.isCancelled)
        try assertOnlySource(directory, input)
    }

    @Test
    func cooperativeDeadlineDoesNotPublishAFile() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = try source(directory)
        do {
            _ = try await HanlinAppleMediaService().executeAudioConversion(request(), inputs: [.fileURL(input)],
                outputURL: directory.appendingPathComponent("not-published.wav"), inputBudget: .standard,
                limits: .init(timeoutSeconds: 0.000000001))
            Issue.record("Expired operation returned output")
        } catch { #expect(invalidCode(error) == "media_audio_conversion_deadline_exceeded") }
        try assertOnlySource(directory, input)
    }

    @Test
    func invalidAudioLeavesSourceAndDirectoryUnchanged() async throws {
        let directory = try root(); defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("source.wav"), data = Data("not an audio file".utf8)
        try data.write(to: input)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleMediaService().executeAudioConversion(request(), inputs: [.fileURL(input)],
                outputURL: directory.appendingPathComponent("not-published.wav"))
        }
        #expect(try Data(contentsOf: input) == data)
        try assertOnlySource(directory, input)
    }
    #endif
}
