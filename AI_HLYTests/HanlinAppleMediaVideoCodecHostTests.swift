import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original VideoToolbox Host admission and query transport", .serialized)
@MainActor
struct HanlinAppleMediaVideoCodecHostTests {
    @Test(arguments: VideoCodecHostFixtures.operationIDs)
    func exactKnownOperationsUseTheOriginalNativeDecoder(_ id: String) throws {
        let operation = try #require(HanlinAppleMediaVideoCodecHostRequest.operation(for: id))
        var parameters = VideoCodecHostFixtures.parameters(for: id)
        let host = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: id,
            parametersJSON: VideoCodecHostFixtures.json(.object(parameters)), inputCount: 0)
        parameters["operation"] = .string(operation.rawValue)
        let native = try HanlinMediaVideoCodecRequest.decode(VideoCodecHostFixtures.json(.object(parameters)))
        #expect(host == native)
        #expect(host.operation == operation)
        #expect(host.maximumResults == nil && host.includeStandardDefinitionDVEncoders == nil)
    }

    @Test(arguments: ["video_encoders", "media.video_encoders.extra", "media.videoEncoders",
        "media.inspect_asset", "media.convert_audio", "speech.video_encoders", "media. video_encoders"])
    func unrelatedOperationsAreRejectedBeforeParametersParsing(_ id: String) {
        #expect(HanlinAppleMediaVideoCodecHostRequest.operation(for: id) == nil)
        #expect(throws: HanlinHostServiceError.self) {
            _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: id,
                parametersJSON: "not JSON", inputCount: 0)
        }
    }

    @Test(arguments: [-1, 1, 2, Int.max])
    func everyExternalResourceCountIsRejectedBeforeParsing(_ count: Int) {
        #expect(throws: HanlinHostServiceError.self) {
            _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
                parametersJSON: "not JSON", inputCount: count)
        }
    }

    @Test(arguments: ["[]", "null", "true", "17", "\"video_encoders\""])
    func parametersMustRemainAnObject(_ wire: String) {
        #expect(throws: HanlinHostServiceError.self) {
            _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
                parametersJSON: wire, inputCount: 0)
        }
    }

    @Test(arguments: [HanlinJSONValue.null, .string("media.video_encoders"),
        .string("video_encoder_properties"), .string("inspect_asset"), .integer(1)])
    func suppliedOperationCannotBeReinterpreted(_ operation: HanlinJSONValue) throws {
        let json = try VideoCodecHostFixtures.json(.object(["operation": operation]))
        #expect(throws: HanlinHostServiceError.self) {
            _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
                parametersJSON: json, inputCount: 0)
        }
    }

    @Test(arguments: [false, true])
    func explicitDVBooleanRemainsDistinctFromNativeDefault(_ include: Bool) throws {
        let request = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
            parametersJSON: VideoCodecHostFixtures.json(.object([
                "operation": .string("video_encoders"),
                "includeStandardDefinitionDVEncoders": .bool(include), "maximumResults": .integer(1)
            ])), inputCount: 0)
        #expect(request.includeStandardDefinitionDVEncoders == include)
        #expect(request.maximumResults == 1)
        let omitted = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
            parametersJSON: "{}", inputCount: 0)
        #expect(omitted.includeStandardDefinitionDVEncoders == nil && omitted.maximumResults == nil)
    }

    @Test func rawUTF8ExactAndExcessBoundariesPrecedeAnyJSONParsing() throws {
        let maximum = HanlinMediaVideoCodecLimits.standard.maximumRequestByteCount
        let exact = "{}" + String(repeating: " ", count: maximum - 2)
        let admitted = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
            parametersJSON: exact, inputCount: 0)
        #expect(admitted.operation == .encoders)
        for wire in [exact + " ", String(repeating: "א", count: maximum / 2 + 1)] {
            do {
                _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
                    parametersJSON: wire, inputCount: 0)
                Issue.record("The known-operation byte ceiling did not reject excess input.")
            } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
                #expect(reason.hasSuffix("video_codec_request_byte_limit_exceeded"))
            }
        }
    }

    @Test(arguments: ["path", "url", "inputBase64", "grant", "workspace", "limits", "inputBudget", "maximumResults"])
    func unknownAuthorityAndNullFieldsRetainStrictNativeAdmission(_ field: String) throws {
        let parameters: HanlinObject<HanlinJSONValue> = [field: field == "maximumResults" ? .null : .string("unissued")]
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
                parametersJSON: VideoCodecHostFixtures.json(.object(parameters)), inputCount: 0)
        }
    }

    @Test(arguments: ["negative-codec", "overflow-codec", "fractional-codec", "duplicate-codecs",
        "negative-width", "extra-codecs", "DV-on-properties", "result-limit"])
    func nativeNumericAndOperationSpecificRulesAreNotReplaced(_ scenario: String) throws {
        var id = "media.video_encoder_properties"
        var parameters = VideoCodecHostFixtures.parameters(for: id)
        switch scenario {
        case "negative-codec": parameters["codecType"] = .integer(-1)
        case "overflow-codec": parameters["codecType"] = .integer(Int64(UInt32.max) + 1)
        case "fractional-codec": parameters["codecType"] = .number(1.5)
        case "duplicate-codecs":
            id = "media.video_hardware_decode"
            parameters = ["codecTypes": .array([.integer(1), .integer(1)])]
        case "negative-width": parameters["width"] = .integer(-1)
        case "extra-codecs": parameters["codecTypes"] = .array([.integer(1)])
        case "DV-on-properties": parameters["includeStandardDefinitionDVEncoders"] = .bool(false)
        default: parameters["maximumResults"] = .integer(Int64(HanlinMediaVideoCodecLimits.standard.maximumResults) + 1)
        }
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: id,
                parametersJSON: VideoCodecHostFixtures.json(.object(parameters)), inputCount: 0)
        }
    }

    @Test func exactUInt32CodecAndExplicitEncoderIdentityArePreserved() throws {
        let hardware = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_hardware_decode",
            parametersJSON: #"{"codecTypes":[0,4294967295]}"#, inputCount: 0)
        #expect(hardware.codecTypes == [0, UInt32.max])
        var parameters = VideoCodecHostFixtures.parameters(for: "media.video_encoder_properties")
        parameters["encoderID"] = .string("com.apple.videotoolbox.videoencoder.ave.avc")
        let properties = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoder_properties",
            parametersJSON: VideoCodecHostFixtures.json(.object(parameters)), inputCount: 0)
        #expect(properties.encoderID == "com.apple.videotoolbox.videoencoder.ave.avc")
        #expect(properties.width == 64 && properties.height == 64 && properties.codecType == 1_635_148_593)
    }

    @Test func cancellationBeforeTheOriginalQueryIsNotAResultReceipt() async throws {
        let broker = HanlinSystemServicesBroker()
        let request = HanlinMediaVideoCodecRequest(operation: .encoders)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await broker.executeMediaVideoCodecRequest(request, context: .forAgent())
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test func actualHostHardwareQueryRetainsTheOriginalDTOWithoutFileMetadata() async throws {
        var request = HanlinMediaVideoCodecRequest(operation: .hardwareDecode)
        request.codecTypes = [0, UInt32.max]
        let original = try await HanlinAppleMediaService().executeVideoCodec(request)
        let encoded = try await HanlinSystemServicesBroker().executeMediaVideoCodecRequest(request, context: .forAgent())
        let transported = try VideoCodecHostFixtures.result(encoded)
        #expect(transported == original)
        let value = try HanlinJSONValue.decodeCanonicalJSON(Data(encoded.utf8), limits: .unbounded)
        guard case let .object(object) = value else { Issue.record("Expected original DTO object."); return }
        #expect(object["hostOutputs"] == nil && object["receipt"] == nil)
        #expect(transported.hardwareDecode?.map(\.codecType) == [0, UInt32.max])
    }

    @Test func nativeOSStatusIsNotTurnedIntoAnEmptySuccessOrNewError() async throws {
        var request = HanlinMediaVideoCodecRequest(operation: .encoderProperties)
        request.codecType = 1_635_148_593; request.width = 64; request.height = 64
        request.encoderID = "hanlin.explicit.invalid.encoder.\(UUID().uuidString)"
        var originalError: NSError?
        do {
            _ = try await HanlinAppleMediaService().executeVideoCodec(request)
            Issue.record("The explicit nonexistent native encoder unexpectedly succeeded.")
        } catch { originalError = error as NSError }
        let expected = try #require(originalError)
        #expect(expected.domain == NSOSStatusErrorDomain)
        do {
            _ = try await HanlinSystemServicesBroker().executeMediaVideoCodecRequest(request, context: .forAgent())
            Issue.record("The original Host must preserve the native query error.")
        } catch {
            let actual = error as NSError
            #expect(actual.domain == expected.domain && actual.code == expected.code)
        }
    }

    @Test func installedCatalogRetainsQuerySchemasWithoutInventedOutputReceipts() async throws {
        let entries = try await VideoCodecHostFixtures.installedDescriptors()
        for id in VideoCodecHostFixtures.operationIDs {
            let bound = try #require(entries.first { $0.operationID == id })
            let native = try #require(HanlinAppleCapabilityCatalog.mediaVideoCodecOperations.first { $0.operationID == id })
            let expected = try HanlinJSONValue.decodeCanonicalJSON(Data(native.responseSchemaJSON.utf8), limits: .unbounded)
            let actual = try HanlinJSONValue.decodeCanonicalJSON(Data(bound.responseSchemaJSON.utf8), limits: .unbounded)
            #expect(actual == expected)
            #expect(bound.toolIDs == ["apple_media"])
            #expect(!bound.responseSchemaJSON.contains("hostOutputs"))
            #expect(!bound.responseSchemaJSON.contains("HanlinMediaExportReceipt"))
            #expect(!bound.responseSchemaJSON.contains("HanlinMediaFrame"))
        }
    }

    @Test func installedKnownQueryRejectsResourcesInsteadOfReadingAFile() async throws {
        _ = try await VideoCodecHostFixtures.installedDescriptors()
        await #expect(throws: HanlinHostServiceError.self) {
            _ = try await HanlinSystemServicesBroker().executeApple(operationID: "media.video_encoders",
                parametersJSON: "{}", context: .forAgent(), inputs: [.data(Data([1, 2, 3]))])
        }
    }
}

@MainActor
enum VideoCodecHostFixtures {
    nonisolated static let operationIDs = ["media.video_encoders", "media.video_encoder_properties", "media.video_hardware_decode"]

    static func parameters(for id: String) -> HanlinObject<HanlinJSONValue> {
        switch id {
        case "media.video_encoder_properties":
            ["codecType": .integer(1_635_148_593), "width": .integer(64), "height": .integer(64)]
        case "media.video_hardware_decode":
            ["codecTypes": .array([.integer(0), .integer(Int64(UInt32.max))])]
        default: [:]
        }
    }

    static func json(_ value: HanlinJSONValue) throws -> String {
        String(decoding: try value.canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    static func result(_ json: String) throws -> HanlinMediaVideoCodecResult {
        try HanlinAppleJSONValueTransport.decodedDTOData(HanlinMediaVideoCodecResult.self, from: Data(json.utf8))
    }

    static func encode(_ result: HanlinMediaVideoCodecResult) throws -> String {
        String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
    }

    static func installedDescriptors() async throws -> [HanlinAppleCapabilityDescriptor] {
        let wire = try await HanlinSystemServicesBroker().invokeApple(operation: "apple.catalog",
            payloadJSON: "{}", context: .forAgent())
        let entries = try HanlinAppleJSONValueTransport.decodedDTOData([HanlinAppleCapabilityDescriptor].self,
            from: Data(wire.utf8))
        // Prevent an unknown-operation result from masquerading as new Host
        // admission coverage before the original owner composes the catalog.
        for id in operationIDs { try #require(entries.contains { $0.operationID == id }) }
        return entries
    }

    // Exact captured cac2 native DTO bytes, not a new native execution. Source
    // hashes are listed in MEDIA_VIDEO_CODEC_HOST.md; no grants are carried.
    static let encodersJSON = #"{"encoders":[{"codecName":"24-bit RGB","codecType":24,"displayName":"24-bit RGB","encoderID":"com.apple.videotoolbox.videoencoder.24rgb","encoderName":"Apple 24-bit RGB","performanceRating":{"numberObjCType":"i","numberString":"0"},"unprojectedNativeKeys":[]}],"encodersTruncated":true,"nativeEncoderCount":27,"operation":"video_encoders","warnings":[]}"#
    static let propertiesJSON = #"{"encoderProperties":{"codecType":1635148593,"fourCC":"avc1","height":64,"nativePropertyCount":139,"properties":[{"key":"AllowCompressedPixelFormats","unprojectedNativeKeys":[]}],"requestedEncoderID":"com.apple.videotoolbox.videoencoder.ave.avc","selectedEncoderID":"com.apple.videotoolbox.videoencoder.ave.avc","truncated":true,"width":64},"operation":"video_encoder_properties","warnings":[]}"#
    static let hardwareJSON = #"{"hardwareDecode":[{"codecType":1635148593,"fourCC":"avc1","hardwareDecodeSupported":true},{"codecType":1752589105,"fourCC":"hvc1","hardwareDecodeSupported":true},{"codecType":0,"hardwareDecodeSupported":false},{"codecType":4294967295,"hardwareDecodeSupported":false}],"operation":"video_hardware_decode","warnings":[]}"#
    static let uint64ProjectionJSON = #"{"kind":"number","number":{"numberObjCType":"Q","numberString":"18446744073709551615"}}"#
    static let propertyProjectionJSON = #"{"documentation":"Native developer documentation","key":"ActualPropertyKey","nativeType":"Enumeration","readWriteStatus":"ReadOnly","shouldBeSerialized":true,"supportedValues":[{"kind":"string","stringValue":"native"},{"booleanValue":true,"kind":"boolean"},{"kind":"number","number":{"numberObjCType":"q","numberString":"1"}},{"kind":"unsupported","unsupportedNativeTypeID":"42"}],"unprojectedNativeKeys":["FutureMetadata"]}"#
}
