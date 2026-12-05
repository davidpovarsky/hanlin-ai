import Foundation
import Testing
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor VideoCodecAttachmentReadProbe {
    var reads = 0
    func read() -> Data { reads += 1; return Data([1, 2, 3]) }
}

@Suite("Original VideoToolbox Tool and capability presentation", .serialized)
@MainActor
struct HanlinAppleMediaVideoCodecToolTests {
    @Test(arguments: VideoCodecHostFixtures.operationIDs)
    func toolAndDirectHostShareStrictNativeAdmission(_ id: String) throws {
        let parameters = VideoCodecHostFixtures.parameters(for: id)
        let handles = try AppleNativeTool.validateMediaVideoCodecInputs(operationID: id,
            parameters: parameters, attachments: nil)
        let native = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: id,
            parametersJSON: VideoCodecHostFixtures.json(.object(parameters)), inputCount: handles.count)
        #expect(handles.isEmpty)
        #expect(native.operation.rawValue == String(id.dropFirst("media.".count)))
    }

    @Test(arguments: [HanlinJSONValue.null, .array([]), .array([.string("handle")]),
        .string("handle"), .object(["grant": .string("unissued")]), .integer(1)])
    func anyAttachmentEnvelopeIsRejectedBeforeResolution(_ attachment: HanlinJSONValue) {
        #expect(throws: HanlinHostServiceError.self) {
            _ = try AppleNativeTool.validateMediaVideoCodecInputs(operationID: "media.video_encoders",
                parameters: [:], attachments: attachment)
        }
    }

    @Test(arguments: ["omitted", "false", "true"])
    func optionalDVChoiceIsNotCoercedByTheTool(_ choice: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        if choice != "omitted" { parameters["includeStandardDefinitionDVEncoders"] = .bool(choice == "true") }
        _ = try AppleNativeTool.validateMediaVideoCodecInputs(operationID: "media.video_encoders",
            parameters: parameters, attachments: nil)
        let request = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: "media.video_encoders",
            parametersJSON: VideoCodecHostFixtures.json(.object(parameters)), inputCount: 0)
        #expect(request.includeStandardDefinitionDVEncoders == (choice == "omitted" ? nil : choice == "true"))
    }

    @Test(arguments: ["encoder-string", "codec-count", "foreign-key", "nested-value"])
    func alreadyParsedParametersUseBoundedOriginalEncoding(_ scenario: String) throws {
        var id = "media.video_encoder_properties"
        var parameters = VideoCodecHostFixtures.parameters(for: id)
        let limits = HanlinMediaVideoCodecLimits.standard
        switch scenario {
        case "encoder-string": parameters["encoderID"] = .string(String(repeating: "א", count: limits.maximumStringUTF8Bytes))
        case "codec-count":
            id = "media.video_hardware_decode"
            parameters = ["codecTypes": .array((0...limits.maximumCodecTypes).map { .integer(Int64($0)) })]
        case "foreign-key": parameters["resourceGrant"] = .string("unissued")
        default: parameters["encoderID"] = .object(["one": .object(["two": .object(["three": .integer(1)])])])
        }
        #expect(throws: (any Error).self) {
            _ = try AppleNativeTool.validateMediaVideoCodecInputs(operationID: id,
                parameters: parameters, attachments: nil)
        }
    }

    @Test func actualNativeEncoderFixtureRetainsIdentityCountsAndAbsentMetadata() throws {
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encodersJSON)
        let main = try #require(cards.first)
        let encoder = try #require(main.children.first { $0.id == "video-encoder-0" })
        #expect(main.type == .card)
        #expect(field(main, "native-count") == "27" && field(main, "returned-count") == "1")
        #expect(field(main, "native-truncated") == RuntimeL10n.appleNative("Yes"))
        #expect(field(main, "preview-count") == "1" && field(main, "preview-omitted") == nil)
        #expect(field(encoder, "codec") == "24" && field(encoder, "fourcc") == nil)
        #expect(field(encoder, "hardware-accelerated") == nil && field(encoder, "instance-limit") == nil)
        #expect(field(encoder, "performance-rating") == "0 (i)")
        #expect(encoder.actions.first { $0.id == "video-encoder-copy-0" }?.text == "com.apple.videotoolbox.videoencoder.24rgb")
        #expect(allBlocks(cards).allSatisfy { $0.file == nil && $0.url == nil })
    }

    @Test func actualPropertyQueryKeepsRequestedSelectedEncoderAndNativeCount() throws {
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.propertiesJSON)
        let main = try #require(cards.first)
        #expect(field(main, "codec") == "1635148593" && field(main, "fourcc") == "avc1")
        #expect(field(main, "width") == "64" && field(main, "height") == "64")
        #expect(field(main, "native-count") == "139" && field(main, "returned-count") == "1")
        #expect(field(main, "requested-encoder") == "com.apple.videotoolbox.videoencoder.ave.avc")
        #expect(field(main, "selected-encoder") == "com.apple.videotoolbox.videoencoder.ave.avc")
        let property = try #require(main.children.first { $0.id == "video-property-0" })
        #expect(property.title == "AllowCompressedPixelFormats")
        #expect(field(property, "serialized") == nil && field(property, "native-type") == nil)
    }

    @Test func actualHardwareResponsesPreserveFalseAndFullUInt32Identity() throws {
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.hardwareJSON)
        let main = try #require(cards.first)
        let zero = try #require(main.children.first { $0.id == "video-hardware-2" })
        let maximum = try #require(main.children.first { $0.id == "video-hardware-3" })
        #expect(field(zero, "codec") == "0" && field(maximum, "codec") == "4294967295")
        #expect(field(zero, "hardware-decode") == RuntimeL10n.appleNative("No"))
        #expect(field(maximum, "hardware-decode") == RuntimeL10n.appleNative("No"))
        #expect(field(maximum, "fourcc") == nil)
        #expect(maximum.actions.first?.text == "4294967295")
        #expect(main.type == .card && field(main, "returned-count") == "4")
    }

    @Test(arguments: ["hardware", "instances", "reordering"])
    func reportedFalseMetadataIsDifferentFromAbsentMetadata(_ name: String) throws {
        var result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.encodersJSON)
        var encoder = try #require(result.encoders?.first)
        let id: String
        switch name {
        case "hardware": encoder.hardwareAccelerated = false; id = "hardware-accelerated"
        case "instances": encoder.hasInstanceLimit = false; id = "instance-limit"
        default: encoder.supportsFrameReordering = false; id = "frame-reordering"
        }
        result.encoders = [encoder]
        let changed = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let original = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encodersJSON)
        let changedEncoder = try #require(changed.first?.children.first)
        let originalEncoder = try #require(original.first?.children.first)
        #expect(field(changedEncoder, id) == RuntimeL10n.appleNative("No"))
        #expect(field(originalEncoder, id) == nil)
    }

    @Test func nativeUInt64ProjectionIsNeverConvertedThroughDouble() throws {
        var result = try propertyProjectionResult()
        let scalar = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinMediaVideoCodecValue.self,
            from: Data(VideoCodecHostFixtures.uint64ProjectionJSON.utf8))
        result.encoderProperties?.properties[0].minimum = scalar
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let property = try #require(cards.first?.children.first { $0.id == "video-property-0" })
        #expect(field(property, "minimum") == "18446744073709551615 (Q)")
        #expect(property.actions.first { $0.id == "video-property-minimum-copy-0" }?.text == "18446744073709551615 (Q)")
        #expect(!visibleText(cards).contains("18446744073709551616"))
    }

    @Test func originalProjectedScalarKindsAndUnmappedNativeKeysRemainVisible() throws {
        let result = try propertyProjectionResult()
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let property = try #require(cards.first?.children.first { $0.id == "video-property-0" })
        #expect(field(property, "native-type") == "Enumeration" && field(property, "access") == "ReadOnly")
        #expect(field(property, "serialized") == RuntimeL10n.appleNative("Yes"))
        #expect(field(property, "supported-count") == "4")
        #expect(property.children.first { $0.id == "video-property-value-0-0" }?.body == "native")
        #expect(property.children.first { $0.id == "video-property-value-0-1" }?.body == RuntimeL10n.appleNative("Yes"))
        #expect(property.children.first { $0.id == "video-property-value-0-2" }?.body == "1 (q)")
        #expect(property.children.first { $0.id == "video-property-value-0-3" }?.body == RuntimeL10n.appleNative("videoCodec.unprojectedValue") + ": 42")
        #expect(property.children.first { $0.id == "video-unprojected-property-0" }?.body == "FutureMetadata")
    }

    @Test func boundedUIPreviewDoesNotInventNativeTruncationOrPartialFailure() throws {
        var result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.encodersJSON)
        let encoder = try #require(result.encoders?.first)
        // Authored presentation stress fixture, not a claimed native inventory.
        result.encoders = Array(repeating: encoder, count: 26)
        result.nativeEncoderCount = 26; result.encodersTruncated = false
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let main = try #require(cards.first)
        #expect(main.children.count == 24 && main.type == .card)
        #expect(field(main, "native-count") == "26" && field(main, "returned-count") == "26")
        #expect(field(main, "native-truncated") == RuntimeL10n.appleNative("No"))
        #expect(field(main, "preview-count") == "24" && field(main, "preview-omitted") == "2")
    }

    @Test func supportedValuePreviewStatesActualReturnedAndShownCounts() throws {
        var result = try propertyProjectionResult()
        let value = try #require(result.encoderProperties?.properties.first?.supportedValues?.first)
        result.encoderProperties?.properties[0].supportedValues = Array(repeating: value, count: 10)
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let property = try #require(cards.first?.children.first { $0.id == "video-property-0" })
        #expect(field(property, "supported-count") == "10" && field(property, "supported-preview-count") == "8")
        #expect(property.children.filter { $0.id.hasPrefix("video-property-value-") }.count == 8)
        #expect(cards.first?.type == .card)
    }

    @Test func shortenedIdentifierKeepsAnExactExplicitCopyWithoutNavigation() throws {
        var result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.encodersJSON)
        let full = "https://example.invalid/" + String(repeating: "א", count: 600)
        result.encoders?[0].encoderID = full
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let encoder = try #require(cards.first?.children.first { $0.id == "video-encoder-0" })
        #expect(field(encoder, "encoder-id")?.hasSuffix("…") == true)
        #expect(encoder.actions.first { $0.id == "video-encoder-copy-0" }?.text == full)
        #expect(cards.first?.footnote?.contains(RuntimeL10n.appleNative("videoCodec.shortenedText")) == true)
        let blocks = allBlocks(cards)
        #expect(blocks.allSatisfy { $0.file == nil && $0.url == nil && $0.imageURL == nil })
        #expect(blocks.flatMap(\.actions).allSatisfy { $0.type == .copyText && $0.url == nil && $0.route == nil && $0.file == nil })
        #expect(!visibleText(cards).contains("{\"encoders\""))
    }

    @Test(arguments: ["encoders", "properties"])
    func genuineEmptyResultShapesRemainEmptyFindings(_ kind: String) throws {
        var result = try VideoCodecHostFixtures.result(kind == "encoders"
            ? VideoCodecHostFixtures.encodersJSON : VideoCodecHostFixtures.propertiesJSON)
        if kind == "encoders" {
            result.encoders = []; result.nativeEncoderCount = 0; result.encodersTruncated = false
        } else {
            result.encoderProperties?.properties = []
            result.encoderProperties?.nativePropertyCount = 0
            result.encoderProperties?.truncated = false
        }
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let main = try #require(cards.first)
        #expect(cards.first?.type == .card && cards.first?.body == RuntimeL10n.appleNative("videoCodec.empty"))
        #expect(cards.first?.children.isEmpty == true)
        #expect(field(main, "native-count") == "0")
    }

    @Test(arguments: ["missing-encoders", "missing-total", "negative-total", "total-below-returned",
        "truncation-mismatch", "foreign-result", "missing-properties", "missing-hardware"])
    func inconsistentResultsAreNotRenderedAsSuccessfulQueries(_ change: String) throws {
        var result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.encodersJSON)
        switch change {
        case "missing-encoders": result.encoders = nil
        case "missing-total": result.nativeEncoderCount = nil
        case "negative-total": result.nativeEncoderCount = -1
        case "total-below-returned": result.nativeEncoderCount = 0
        case "truncation-mismatch": result.encodersTruncated = false
        case "foreign-result": result.hardwareDecode = []
        case "missing-properties":
            result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.propertiesJSON)
            result.encoderProperties = nil
        default:
            result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.hardwareJSON)
            result.hardwareDecode = nil
        }
        #expect(throws: HanlinHostServiceError.self) {
            _ = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        }
    }

    @Test(arguments: [#"{"kind":"string"}"#, #"{"kind":"boolean","booleanValue":true,"stringValue":"extra"}"#,
        #"{"kind":"number"}"#, #"{"kind":"unsupported","unsupportedNativeTypeID":""}"#])
    func malformedTaggedScalarsNeverBecomeFakeValues(_ json: String) throws {
        var result = try propertyProjectionResult()
        let value = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinMediaVideoCodecValue.self, from: Data(json.utf8))
        result.encoderProperties?.properties[0].minimum = value
        #expect(throws: HanlinHostServiceError.self) {
            _ = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        }
    }

    @Test func oversizedMalformedResponseIsRejectedBeforeDTOParsing() {
        let limit = HanlinMediaVideoCodecLimits.standard.maximumResponseByteCount
        let wire = String(repeating: "א", count: limit / 2 + 1)
        #expect(throws: HanlinHostServiceError.self) {
            _ = try AppleNativeTool.mediaVideoCodecResultBlocks(json: wire)
        }
    }

    @Test func warningPreviewReportsItsActualSizeWithoutCreatingAnErrorResult() throws {
        var result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.encodersJSON)
        result.warnings = (0..<9).map { "Authored warning fixture \($0)" }
        let cards = try AppleNativeTool.mediaVideoCodecResultBlocks(json: VideoCodecHostFixtures.encode(result))
        let warning = try #require(cards.first?.children.first { $0.id == "video-native-warnings" })
        #expect(field(warning, "warning-count") == "9" && field(warning, "warning-preview-count") == "8")
        #expect(cards.first?.type == .card)
    }

    @Test(arguments: ["attachment", "foreign", "operation", "null", "codec-type"])
    func installedToolRejectsBeforeTheOriginalAttachmentResolver(_ scenario: String) async throws {
        let tool = AppleNativeTool(kind: .media)
        try requireInstalledToolSchema(tool)
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        var envelope: HanlinObject<HanlinJSONValue> = ["operationID": .string("media.video_encoders")]
        switch scenario {
        case "attachment": envelope["inputAttachments"] = .array([.string("unissued-handle")])
        case "foreign": parameters["outputURL"] = .string("/unissued/output.mov")
        case "operation": parameters["operation"] = .string("inspect_asset")
        case "null": parameters["includeStandardDefinitionDVEncoders"] = .null
        default: parameters["codecType"] = .integer(1)
        }
        envelope["parameters"] = .object(parameters)
        let probe = VideoCodecAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await probe.read() })
        let reply = await tool.execute(argumentsJSON: try VideoCodecHostFixtures.json(.object(envelope)), context: context)
        let reads = await probe.reads
        #expect(reply.isError && reads == 0)
    }

    @Test func installedSuccessfulReadIsNotMisclassifiedByTheLegacyMediaResultDecoder() async throws {
        let tool = AppleNativeTool(kind: .media)
        try requireInstalledToolSchema(tool)
        let envelope: HanlinJSONValue = .object(["operationID": .string("media.video_hardware_decode"),
            "parameters": .object(VideoCodecHostFixtures.parameters(for: "media.video_hardware_decode"))])
        let reply = await tool.execute(argumentsJSON: try VideoCodecHostFixtures.json(envelope),
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString, requestID: UUID().uuidString))
        #expect(!reply.isError)
        #expect(reply.uiBlocks.first?.id == "video-codec-result" && reply.uiBlocks.first?.type == .card)
        #expect(allBlocks(reply.uiBlocks).allSatisfy { $0.file == nil && $0.url == nil })
    }

    private func requireInstalledToolSchema(_ tool: AppleNativeTool) throws {
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let schema = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        try #require(Set(VideoCodecHostFixtures.operationIDs).isSubset(of: Set(ids)))
    }

    private func propertyProjectionResult() throws -> HanlinMediaVideoCodecResult {
        var result = try VideoCodecHostFixtures.result(VideoCodecHostFixtures.propertiesJSON)
        let property = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinMediaVideoEncoderProperty.self,
            from: Data(VideoCodecHostFixtures.propertyProjectionJSON.utf8))
        result.encoderProperties?.properties = [property]
        result.encoderProperties?.nativePropertyCount = 1
        result.encoderProperties?.truncated = false
        return result
    }

    private func field(_ block: NativeUIBlock, _ id: String) -> String? {
        block.keyValues.first { $0.id == id }?.value
    }

    private func allBlocks(_ blocks: [NativeUIBlock]) -> [NativeUIBlock] {
        blocks.flatMap { [$0] + allBlocks($0.children) }
    }

    private func visibleText(_ blocks: [NativeUIBlock]) -> String {
        allBlocks(blocks).flatMap { block in
            [block.title, block.subtitle, block.body, block.footnote].compactMap { $0 } +
                block.keyValues.flatMap { [$0.key, $0.value] }
        }.joined(separator: "\n")
    }
}
