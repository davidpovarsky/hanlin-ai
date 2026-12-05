import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(VideoToolbox) && !os(watchOS)
import VideoToolbox
import CoreMedia
import CoreFoundation
#endif

@Suite(.serialized)
struct HanlinAppleMediaVideoCodecTests {
    private func propertiesRequest() -> HanlinMediaVideoCodecRequest {
        var value = HanlinMediaVideoCodecRequest(operation: .encoderProperties)
        value.codecType = 0x61766331; value.width = 64; value.height = 64
        return value
    }

    private func errorCode(_ error: any Error) -> String? {
        guard case let .invalidRequest(code)? = error as? HanlinAppleDeviceServiceError else { return nil }
        return code
    }

    private func artifact(_ name: String, data: Data) throws {
        guard let path = ProcessInfo.processInfo.environment["HANLIN_VIDEO_CODEC_ARTIFACT_DIR"] else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileNoSuchFile)
        }
        try data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
    }

    @Test(arguments: ["missing", "foreign", "null", "authority", "policy", "inapplicable", "array", "codecString", "codecNegative", "codecOverflow", "codecFraction"])
    func strictKnownOperationEnvelopeRejectsAmbiguousWire(_ kind: String) throws {
        let json: String
        switch kind {
        case "missing": json = "{}"
        case "foreign": json = #"{"operation":"extract_audio"}"#
        case "null": json = #"{"operation":"video_encoders","maximumResults":null}"#
        case "authority": json = #"{"operation":"video_encoders","fileURL":"file:///private/input"}"#
        case "policy": json = #"{"operation":"video_encoders","maximumRequestByteCount":999999999}"#
        case "inapplicable": json = #"{"operation":"video_encoders","codecType":1}"#
        case "array": json = #"[{"operation":"video_encoders"}]"#
        case "codecString": json = #"{"operation":"video_hardware_decode","codecTypes":["avc1"]}"#
        case "codecNegative": json = #"{"operation":"video_hardware_decode","codecTypes":[-1]}"#
        case "codecOverflow": json = #"{"operation":"video_hardware_decode","codecTypes":[4294967296]}"#
        default: json = #"{"operation":"video_hardware_decode","codecTypes":[1.5]}"#
        }
        #expect(throws: (any Error).self) { try HanlinMediaVideoCodecRequest.decode(json) }
    }

    @Test
    func rawUTF8LimitPrecedesJSONAndTypedSerializationIsAlsoBounded() throws {
        var limits = HanlinMediaVideoCodecLimits.standard; limits.maximumRequestByteCount = 8
        do { _ = try HanlinMediaVideoCodecRequest.decode(String(repeating: "א", count: 5), limits: limits)
            Issue.record("Oversized malformed UTF8 request reached decoding")
        } catch { #expect(errorCode(error) == "media_video_codec_request_byte_limit_exceeded") }
        var request = propertiesRequest(); request.encoderID = "מקודד"
        let raw = String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(request), as: UTF8.self)
        limits.maximumRequestByteCount = raw.utf8.count
        let decoded = try HanlinMediaVideoCodecRequest.decode(raw, limits: limits)
        #expect(decoded == request)
        try request.validate(limits: limits)
        limits.maximumRequestByteCount -= 1
        #expect(throws: HanlinAppleDeviceServiceError.self) { try request.validate(limits: limits) }
        #expect(throws: HanlinAppleDeviceServiceError.self) { try HanlinMediaVideoCodecRequest.decode(raw, limits: limits) }
    }

    @Test(arguments: ["wire", "codecs", "results", "entries", "dimension", "pixels", "string", "aggregate", "values", "response", "resultsVsEntries", "stringVsAggregate"])
    func publicTrustedPolicyRejectsInvalidValuesBeforeWire(_ kind: String) throws {
        var limits = HanlinMediaVideoCodecLimits.standard
        switch kind {
        case "wire": limits.maximumRequestByteCount = 0
        case "codecs": limits.maximumCodecTypes = -1
        case "results": limits.maximumResults = 0
        case "entries": limits.maximumNativeEntries = -1
        case "dimension": limits.maximumDimension = 0
        case "pixels": limits.maximumPixelCount = 0
        case "string": limits.maximumStringUTF8Bytes = 0
        case "aggregate": limits.maximumProjectedUTF8Bytes = 0
        case "values": limits.maximumPropertyValues = 0
        case "response": limits.maximumResponseByteCount = 0
        case "resultsVsEntries": limits.maximumNativeEntries = 1
        default: limits.maximumProjectedUTF8Bytes = 1
        }
        do { try limits.validateWireByteCount(0); Issue.record("Invalid trusted policy admitted wire") }
        catch { #expect(errorCode(error) == "media_video_codec_invalid_trusted_limits") }
    }

    @Test(arguments: ["empty", "tooMany", "duplicate", "foreignField", "missing"])
    func typedCodecCollectionIsBoundedWithoutSilentDeduplication(_ kind: String) throws {
        var value = HanlinMediaVideoCodecRequest(operation: .hardwareDecode)
        switch kind {
        case "empty": value.codecTypes = []
        case "tooMany": value.codecTypes = Array(0...64)
        case "duplicate": value.codecTypes = [1, 1]
        case "foreignField": value.codecTypes = [1]; value.maximumResults = 1
        default: break
        }
        #expect(throws: HanlinAppleDeviceServiceError.self) { try value.validate() }
    }

    @Test(arguments: ["missingCodec", "zero", "negative", "dimension", "pixels", "inapplicable", "emptyID", "UTF8ID", "zeroResults", "highResults"])
    func explicitPropertyCoordinatesAndIdentifierAreBounded(_ kind: String) throws {
        var value = propertiesRequest()
        switch kind {
        case "missingCodec": value.codecType = nil
        case "zero": value.width = 0
        case "negative": value.height = -1
        case "dimension": value.width = 8_193
        case "pixels": value.width = 8_192; value.height = 8_192
        case "inapplicable": value.includeStandardDefinitionDVEncoders = false
        case "emptyID": value.encoderID = ""
        case "UTF8ID": value.encoderID = String(repeating: "א", count: 8_193)
        case "zeroResults": value.maximumResults = 0
        default: value.maximumResults = 513
        }
        #expect(throws: HanlinAppleDeviceServiceError.self) { try value.validate() }
    }

    @Test
    func exactCoordinatesAndUnsignedCodecsSurviveCanonicalTransport() throws {
        var value = propertiesRequest(); value.width = 8_192; value.height = 4_096
        try value.validate()
        var hardware = HanlinMediaVideoCodecRequest(operation: .hardwareDecode); hardware.codecTypes = [0, .max]
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(hardware)
        let decoded = try HanlinMediaVideoCodecRequest.decode(String(decoding: data, as: UTF8.self))
        #expect(decoded == hardware)
        #expect(HanlinAppleMediaService.videoCodecFourCC(0x61766331) == "avc1")
        #expect(HanlinAppleMediaService.videoCodecFourCC(0) == nil)
        #expect(HanlinAppleMediaService.videoCodecFourCC(.max) == nil)
        let policy = HanlinMediaVideoCodecLimits.standard
        try policy.validateWireByteCount(policy.maximumRequestByteCount)
        #expect(throws: HanlinAppleDeviceServiceError.self) { try policy.validateWireByteCount(-1) }
        #expect(throws: HanlinAppleDeviceServiceError.self) { try policy.validateWireByteCount(policy.maximumRequestByteCount + 1) }
    }

    @Test
    func descriptorsAndOriginalGeneratorKeepOperationsAndScalarUnionExact() throws {
        let entries = HanlinAppleCapabilityCatalog.mediaVideoCodecOperations
        #expect(Set(entries.map(\.operationID)) == ["media.video_encoders", "media.video_encoder_properties", "media.video_hardware_decode"])
        for entry in entries {
            let operation = try #require(HanlinMediaVideoCodecOperation(rawValue: String(entry.operationID.dropFirst(6))))
            let request = try entry.requestSchemaObject()
            #expect(Set((request["properties"] as? [String: Any] ?? [:]).keys) == operation.requestKeys)
            #expect(entry.mayRequestSystemPermission == false)
            #expect(entry.exposure["builtinTool"] == "notExposed")
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
        _ = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: HanlinAppleCapabilityCatalog.mediaOperations +
            HanlinAppleCapabilityCatalog.mediaAudioConversionOperations + entries)
        #expect(declarations.contains("HanlinMediaVideoNativeNumber"))
        #expect(declarations.contains("\"numberString\": string"))
        #expect(declarations.contains("\"unsupportedNativeTypeID\": string"))
        try artifact("video-codec.d.ts", data: Data(declarations.utf8))
        try artifact("descriptors.json", data: JSONEncoder().encode(entries))
        var hardware = HanlinMediaVideoCodecRequest(operation: .hardwareDecode); hardware.codecTypes = [0, .max]
        try artifact("request-hardware.json", data: HanlinAppleJSONValueTransport.encodedDTOData(hardware))
        try artifact("request-properties.json", data: HanlinAppleJSONValueTransport.encodedDTOData(propertiesRequest()))
        try artifact("request-encoders.json", data: HanlinAppleJSONValueTransport.encodedDTOData(HanlinMediaVideoCodecRequest(operation: .encoders)))
    }

    @Test
    func preCancelledTaskDoesNotReturnNativeCapabilityResult() async throws {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMediaService().executeVideoCodec(.init(operation: .encoders))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(VideoToolbox) && !os(watchOS)
    private func rawEncoders(_ includeDV: Bool?) throws -> NSArray {
        let options: CFDictionary? = includeDV.map {
            [kVTVideoEncoderListOption_IncludeStandardDefinitionDVEncoders as String: $0] as CFDictionary
        }
        var result: CFArray?
        let status = VTCopyVideoEncoderList(options, &result)
        #expect(status == noErr)
        return try #require(result) as NSArray
    }

    @Test(arguments: ["default", "false", "true"])
    func actualEncoderListRetainsOriginalIdentityAndTruncation(_ option: String) async throws {
        let includeDV: Bool? = option == "default" ? nil : option == "true"
        let direct = try rawEncoders(includeDV)
        var request = HanlinMediaVideoCodecRequest(operation: .encoders)
        request.includeStandardDefinitionDVEncoders = includeDV; request.maximumResults = 1
        let result = try await HanlinAppleMediaService().executeVideoCodec(request)
        #expect(result.nativeEncoderCount == direct.count)
        let encoders = try #require(result.encoders)
        #expect(encoders.count == min(1, direct.count))
        #expect(result.encodersTruncated == (direct.count > encoders.count))
        if let first = encoders.first {
            let row = try #require(direct.firstObject as? NSDictionary)
            #expect(first.encoderID == (row[kVTVideoEncoderList_EncoderID as String] as? String))
            #expect(first.codecType == (row[kVTVideoEncoderList_CodecType as String] as? NSNumber)?.uint32Value)
            if row[kVTVideoEncoderList_IsHardwareAccelerated as String] == nil { #expect(first.hardwareAccelerated == nil) }
        }
        #expect(result.encoderProperties == nil && result.hardwareDecode == nil)
        try artifact("native-encoders-" + option + ".json", data: HanlinAppleJSONValueTransport.encodedDTOData(result))
    }

    @Test
    func actualHardwareAnswersMatchNativePerExplicitCodec() async throws {
        var request = HanlinMediaVideoCodecRequest(operation: .hardwareDecode)
        request.codecTypes = [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC, 0, .max]
        let result = try await HanlinAppleMediaService().executeVideoCodec(request)
        let answers = try #require(result.hardwareDecode)
        #expect(answers.map(\.codecType) == request.codecTypes)
        for answer in answers { #expect(answer.hardwareDecodeSupported == VTIsHardwareDecodeSupported(answer.codecType)) }
        #expect(result.encoders == nil && result.encoderProperties == nil)
        try artifact("native-hardware.json", data: HanlinAppleJSONValueTransport.encodedDTOData(result))
    }

    @Test
    func actualSizeQualifiedPropertiesRetainSelectedEncoderAndNativeKeys() async throws {
        var selected: CFString?, native: CFDictionary?
        let status = VTCopySupportedPropertyDictionaryForEncoder(width: 64, height: 64, codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil, encoderIDOut: &selected, supportedPropertiesOut: &native)
        #expect(status == noErr)
        let dictionary = try #require(native) as NSDictionary
        let selectedID = try #require(selected) as String
        var request = propertiesRequest(); request.maximumResults = 1; request.encoderID = selectedID
        let result = try await HanlinAppleMediaService().executeVideoCodec(request)
        let actual = try #require(result.encoderProperties)
        #expect(actual.width == 64 && actual.height == 64 && actual.codecType == kCMVideoCodecType_H264)
        #expect(actual.requestedEncoderID == selectedID && actual.selectedEncoderID == selectedID)
        #expect(actual.nativePropertyCount == dictionary.count)
        #expect(actual.properties.count == min(1, dictionary.count))
        #expect(actual.truncated == (dictionary.count > actual.properties.count))
        let keys = try #require(dictionary.allKeys as? [String]).sorted()
        #expect(actual.properties.map(\.key) == Array(keys.prefix(1)))
        try artifact("native-properties.json", data: HanlinAppleJSONValueTransport.encodedDTOData(result))
    }

    @Test
    func unknownExplicitEncoderPreservesActualOSStatus() async throws {
        let identifier = "invalid.hanlin.test.no-such-native-encoder"
        let specification = [kVTVideoEncoderSpecification_EncoderID as String: identifier] as CFDictionary
        var nativeID: CFString?, nativeProperties: CFDictionary?
        let status = VTCopySupportedPropertyDictionaryForEncoder(width: 64, height: 64, codecType: kCMVideoCodecType_H264,
            encoderSpecification: specification, encoderIDOut: &nativeID, supportedPropertiesOut: &nativeProperties)
        #expect(status != noErr)
        var request = propertiesRequest(); request.encoderID = identifier
        do { _ = try await HanlinAppleMediaService().executeVideoCodec(request)
            Issue.record("Unknown explicit encoder returned fabricated support")
        } catch {
            let actual = error as NSError
            #expect(actual.domain == NSOSStatusErrorDomain)
            #expect(actual.code == Int(status))
            try artifact("native-error.json", data: JSONSerialization.data(withJSONObject: ["domain": actual.domain,
                "code": actual.code, "nativeStatus": Int(status)], options: [.sortedKeys]))
        }
    }

    @Test
    func nativeEntryAndFinalResponseLimitsFailWithoutPartialSuccess() async throws {
        let direct = try rawEncoders(nil)
        #expect(direct.count > 1)
        var limits = HanlinMediaVideoCodecLimits.standard; limits.maximumNativeEntries = 1; limits.maximumResults = 1
        do { _ = try await HanlinAppleMediaService().executeVideoCodec(.init(operation: .encoders), limits: limits)
            Issue.record("Over-limit native encoder dictionary became a partial success")
        } catch { #expect(errorCode(error) == "media_video_codec_native_entry_limit_exceeded") }
        limits = .standard; limits.maximumResponseByteCount = 1
        var request = HanlinMediaVideoCodecRequest(operation: .hardwareDecode); request.codecTypes = [0]
        do { _ = try await HanlinAppleMediaService().executeVideoCodec(request, limits: limits)
            Issue.record("Oversized result escaped response admission")
        } catch { #expect(errorCode(error) == "media_video_codec_response_byte_limit_exceeded") }
    }

    @Test(arguments: ["uint64", "int64", "infinity", "nan"])
    func actualFoundationNumericProjectionRetainsPrecisionAndNativeType(_ kind: String) throws {
        let source: NSNumber
        switch kind {
        case "uint64": source = NSNumber(value: UInt64.max)
        case "int64": source = NSNumber(value: Int64.min)
        case "infinity": source = NSNumber(value: Double.infinity)
        default: source = NSNumber(value: Double.nan)
        }
        var projection = HanlinMediaVideoCodecProjection(limits: .standard)
        let value = try projection.scalar(source)
        #expect(value.kind == .number)
        #expect(value.number?.numberString == source.stringValue)
        #expect(value.number?.numberObjCType == String(cString: source.objCType))
        if kind == "uint64" { #expect(value.number?.numberString == "18446744073709551615") }
        if kind == "int64" { #expect(value.number?.numberString == "-9223372036854775808") }
        let encoded = try HanlinAppleJSONValueTransport.encodedDTOData(value)
        let decoded = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinMediaVideoCodecValue.self, from: encoded)
        #expect(decoded == value)
        try artifact("projection-number-" + kind + ".json", data: encoded)
    }

    @Test
    func absentOrMistypedNativeMetadataIsNotInvented() throws {
        let base: [String: Any] = [kVTVideoEncoderList_CodecType as String: NSNumber(value: 0x61766331 as UInt32),
            kVTVideoEncoderList_EncoderID as String: "native.fixture", "FutureNativeKey": "opaque"]
        var projection = HanlinMediaVideoCodecProjection(limits: .standard)
        let absent = try projection.encoder(base as NSDictionary)
        #expect(absent.hardwareAccelerated == nil && absent.hasInstanceLimit == nil && absent.supportsFrameReordering == nil)
        #expect(absent.unprojectedNativeKeys == ["FutureNativeKey"])
        var malformed = base; malformed[kVTVideoEncoderList_IsHardwareAccelerated as String] = NSNumber(value: 1)
        malformed[kVTVideoEncoderList_CodecName as String] = NSNumber(value: 2)
        let value = try projection.encoder(malformed as NSDictionary)
        #expect(value.hardwareAccelerated == nil && value.codecName == nil)
        #expect(value.unprojectedNativeKeys.contains(kVTVideoEncoderList_IsHardwareAccelerated as String))
        #expect(value.unprojectedNativeKeys.contains(kVTVideoEncoderList_CodecName as String))
    }

    @Test
    func documentedPropertyValuesKeepNativeKindsAndUnknownTypes() throws {
        let source: NSDictionary = [kVTPropertyTypeKey as String: kVTPropertyType_Enumeration as String,
            kVTPropertyReadWriteStatusKey as String: kVTPropertyReadWriteStatus_ReadOnly as String,
            kVTPropertyShouldBeSerializedKey as String: true,
            kVTPropertySupportedValueListKey as String: ["native", NSNumber(value: true), NSNumber(value: 1), NSDate(timeIntervalSince1970: 0)],
            kVTPropertyDocumentationKey as String: "Native developer documentation", "FutureMetadata": "opaque"]
        var projection = HanlinMediaVideoCodecProjection(limits: .standard)
        let value = try projection.property(key: "ActualPropertyKey", dictionary: source)
        let values = try #require(value.supportedValues)
        #expect(values.map(\.kind) == [.string, .boolean, .number, .unsupported])
        #expect(values[0].stringValue == "native" && values[1].booleanValue == true)
        #expect(values[3].unsupportedNativeTypeID == String(CFDateGetTypeID()))
        #expect(value.shouldBeSerialized == true && value.unprojectedNativeKeys == ["FutureMetadata"])
        try artifact("projection-property.json", data: HanlinAppleJSONValueTransport.encodedDTOData(value))
    }

    @Test
    func projectionBudgetsCountActualUTF8AndEveryNativeListValue() throws {
        var limits = HanlinMediaVideoCodecLimits.standard
        limits.maximumStringUTF8Bytes = 4; limits.maximumProjectedUTF8Bytes = 8
        var projection = HanlinMediaVideoCodecProjection(limits: limits)
        _ = try projection.string("אא"); _ = try projection.string("éé")
        #expect(projection.projectedUTF8Bytes == 8)
        #expect(throws: HanlinAppleDeviceServiceError.self) { try projection.string("a") }
        projection = .init(limits: limits)
        #expect(throws: HanlinAppleDeviceServiceError.self) { try projection.string("אאא") }
        limits = .standard; limits.maximumPropertyValues = 1
        projection = .init(limits: limits)
        let properties: NSDictionary = [kVTPropertySupportedValueListKey as String: ["first", "second"]]
        do { _ = try projection.property(key: "nativeProperty", dictionary: properties)
            Issue.record("Native list values escaped the bounded projection")
        } catch { #expect(errorCode(error) == "media_video_codec_native_property_value_limit_exceeded") }
    }
    #endif
}
