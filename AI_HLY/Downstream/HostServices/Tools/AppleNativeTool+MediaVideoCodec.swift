import Foundation
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var mediaVideoCodecToolDescription: String {
        "Query original VideoToolbox capabilities with media.video_encoders, media.video_encoder_properties or media.video_hardware_decode. These three queries accept no files or inputAttachments. List encoders with optional includeStandardDefinitionDVEncoders and maximumResults; omitted settings retain native defaults. Query properties with explicit UInt32 codecType, width and height, and optional exact encoderID/maximumResults. Query hardware decoding with an explicit unique codecTypes array. Preserve exact codec integers, optional returned fourCC, native encoder identities, requested versus selected encoder, optional metadata, decimal native numbers and native counts/truncation. Hardware decoding availability is not software support, performance or a completed encode/decode. Native OSStatus errors remain errors. No codec session, output file, capture, playback or model download is started."
    }

    static func validateMediaVideoCodecInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachments: HanlinJSONValue?) throws -> [String] {
        guard attachments == nil else {
            throw HanlinHostServiceError.invalidRequest("Video codec queries do not accept inputAttachments.")
        }
        guard let operation = HanlinAppleMediaVideoCodecHostRequest.operation(for: operationID) else {
            throw HanlinHostServiceError.invalidRequest("Unknown native video codec query.")
        }
        let limits = HanlinMediaVideoCodecLimits.standard
        // These are already parsed Tool parameters. Reuse the original bounded
        // value encoder; the same native decoder remains the type/default owner.
        // This does not claim pre-Data admission of the outer Tool envelope.
        guard parameters.count <= operation.requestKeys.count,
              parameters.allSatisfy({ operation.requestKeys.contains($0.key) && $0.value != .null }) else {
            throw HanlinHostServiceError.invalidRequest("Unknown, null or inapplicable video codec argument.")
        }
        let encodingLimits = HanlinValueLimits(maximumDepth: 2,
            maximumObjectMembers: operation.requestKeys.count,
            maximumArrayItems: limits.maximumCodecTypes,
            maximumStringBytes: limits.maximumStringUTF8Bytes,
            maximumKeyBytes: limits.maximumStringUTF8Bytes, maximumInlineDataBytes: 0,
            maximumPayloadBytes: limits.maximumRequestByteCount,
            maximumNodes: limits.maximumCodecTypes + operation.requestKeys.count + 1)
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: encodingLimits), as: UTF8.self)
        _ = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: operationID,
            parametersJSON: json, inputCount: 0)
        return []
    }

    static func mediaVideoCodecResultBlocks(json: String) throws -> [NativeUIBlock] {
        guard json.utf8.count <= HanlinMediaVideoCodecLimits.standard.maximumResponseByteCount else {
            throw HanlinHostServiceError.invalidRequest("The video codec result exceeds its original response limit.")
        }
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinMediaVideoCodecResult.self, from: Data(json.utf8))
        var fields: [NativeUIKeyValue] = []
        var children: [NativeUIBlock] = []
        var shortened = false
        let title: String
        let empty: Bool
        switch result.operation {
        case .encoders:
            guard let encoders = result.encoders, let total = result.nativeEncoderCount,
                  let truncated = result.encodersTruncated, total >= encoders.count,
                  truncated == (total > encoders.count), result.encoderProperties == nil,
                  result.hardwareDecode == nil else { throw videoCodecResultError() }
            title = "videoCodec.encodersTitle"
            empty = encoders.isEmpty
            fields = videoCodecCounts(total: total, returned: encoders.count, truncated: truncated)
            for (index, encoder) in encoders.prefix(videoCodecPreviewCount).enumerated() {
                children.append(try videoCodecEncoderBlock(encoder, index: index, shortened: &shortened))
            }
            appendVideoCodecPreviewCount(returned: encoders.count, to: &fields)
        case .encoderProperties:
            guard let properties = result.encoderProperties,
                  properties.nativePropertyCount >= properties.properties.count,
                  properties.truncated == (properties.nativePropertyCount > properties.properties.count),
                  properties.width > 0, properties.height > 0,
                  result.encoders == nil, result.nativeEncoderCount == nil,
                  result.encodersTruncated == nil, result.hardwareDecode == nil else {
                throw videoCodecResultError()
            }
            title = "videoCodec.propertiesTitle"
            empty = properties.properties.isEmpty
            fields = videoCodecCounts(total: properties.nativePropertyCount,
                returned: properties.properties.count, truncated: properties.truncated)
            fields += [videoCodecField("codec", "videoCodec.codecType", String(properties.codecType)),
                videoCodecField("width", "videoCodec.width", String(properties.width)),
                videoCodecField("height", "videoCodec.height", String(properties.height))]
            if let fourCC = properties.fourCC {
                fields.append(videoCodecField("fourcc", "videoCodec.fourCC", videoCodecPreview(fourCC, shortened: &shortened)))
            }
            if let requested = properties.requestedEncoderID {
                fields.append(videoCodecField("requested-encoder", "videoCodec.requestedEncoder", videoCodecPreview(requested, shortened: &shortened)))
            }
            if let selected = properties.selectedEncoderID {
                fields.append(videoCodecField("selected-encoder", "videoCodec.selectedEncoder", videoCodecPreview(selected, shortened: &shortened)))
            }
            for (index, property) in properties.properties.prefix(videoCodecPreviewCount).enumerated() {
                children.append(try videoCodecPropertyBlock(property, index: index, shortened: &shortened))
            }
            appendVideoCodecPreviewCount(returned: properties.properties.count, to: &fields)
        case .hardwareDecode:
            guard let codecs = result.hardwareDecode, result.encoders == nil,
                  result.nativeEncoderCount == nil, result.encodersTruncated == nil,
                  result.encoderProperties == nil else { throw videoCodecResultError() }
            title = "videoCodec.hardwareTitle"
            empty = codecs.isEmpty
            fields = [videoCodecField("returned-count", "videoCodec.returnedCount", String(codecs.count))]
            for (index, codec) in codecs.prefix(videoCodecPreviewCount).enumerated() {
                var values = [videoCodecField("codec", "videoCodec.codecType", String(codec.codecType)),
                    videoCodecField("hardware-decode", "videoCodec.hardwareDecode", videoCodecBoolean(codec.hardwareDecodeSupported))]
                if let fourCC = codec.fourCC {
                    values.append(videoCodecField("fourcc", "videoCodec.fourCC", videoCodecPreview(fourCC, shortened: &shortened)))
                }
                children.append(.init(id: "video-hardware-\(index)", type: .card,
                    title: codec.fourCC.map { videoCodecPreview($0, shortened: &shortened) } ?? String(codec.codecType),
                    body: RuntimeL10n.appleNative("videoCodec.hardwareQueryOnly"), keyValues: values,
                    actions: [videoCodecCopy("video-hardware-copy-\(index)", "videoCodec.copyCodec", String(codec.codecType))],
                    compactItemLimit: 4, allowsExpansion: true))
            }
            appendVideoCodecPreviewCount(returned: codecs.count, to: &fields)
        }
        if !result.warnings.isEmpty {
            let warnings = result.warnings.prefix(videoCodecMetadataPreviewCount).map {
                videoCodecPreview($0, shortened: &shortened)
            }
            children.append(.init(id: "video-native-warnings", type: .text,
                title: RuntimeL10n.appleNative("videoCodec.nativeWarnings"), body: warnings.joined(separator: "\n"),
                keyValues: [videoCodecField("warning-count", "videoCodec.returnedCount", String(result.warnings.count)),
                    videoCodecField("warning-preview-count", "videoCodec.previewCount", String(warnings.count))],
                allowsExpansion: true))
        }
        let footnote = RuntimeL10n.appleNative("videoCodec.queryOnly") + (shortened
            ? " " + RuntimeL10n.appleNative("videoCodec.shortenedText") : "")
        return [.init(id: "video-codec-result", type: .card,
            title: RuntimeL10n.appleNative(title),
            body: RuntimeL10n.appleNative(empty ? "videoCodec.empty" : "videoCodec.reported"),
            footnote: footnote, systemImage: "film", keyValues: fields,
            children: children, compactItemLimit: 4, allowsExpansion: true)]
    }

    private static var videoCodecPreviewCount: Int { 24 }
    private static var videoCodecMetadataPreviewCount: Int { 8 }
    private static var videoCodecTextPreviewCount: Int { 512 }

    private static func videoCodecResultError() -> HanlinHostServiceError {
        .invalidRequest("The native video codec result has inconsistent fields or counts.")
    }

    private static func videoCodecCounts(total: Int, returned: Int, truncated: Bool) -> [NativeUIKeyValue] {
        [videoCodecField("native-count", "videoCodec.nativeCount", String(total)),
         videoCodecField("returned-count", "videoCodec.returnedCount", String(returned)),
         videoCodecField("native-truncated", "videoCodec.nativeTruncated", videoCodecBoolean(truncated))]
    }

    private static func appendVideoCodecPreviewCount(returned: Int, to fields: inout [NativeUIKeyValue]) {
        fields.append(videoCodecField("preview-count", "videoCodec.previewCount", String(min(returned, videoCodecPreviewCount))))
        if returned > videoCodecPreviewCount {
            fields.append(videoCodecField("preview-omitted", "videoCodec.previewOmitted", String(returned - videoCodecPreviewCount)))
        }
    }

    private static func videoCodecField(_ id: String, _ key: String, _ value: String) -> NativeUIKeyValue {
        .init(id: id, key: RuntimeL10n.appleNative(key), value: value)
    }

    private static func videoCodecBoolean(_ value: Bool) -> String {
        RuntimeL10n.appleNative(value ? "Yes" : "No")
    }

    private static func videoCodecPreview(_ value: String, shortened: inout Bool) -> String {
        guard value.count > videoCodecTextPreviewCount else { return value }
        shortened = true
        return String(value.prefix(videoCodecTextPreviewCount)) + "…"
    }

    private static func videoCodecCopy(_ id: String, _ title: String, _ value: String) -> NativeUIAction {
        .init(id: id, type: .copyText, title: RuntimeL10n.appleNative(title),
            systemImage: "doc.on.doc", text: value)
    }

    private static func videoCodecNativeNumber(_ number: HanlinMediaVideoNativeNumber) throws -> String {
        guard !number.numberString.isEmpty, !number.numberObjCType.isEmpty else { throw videoCodecResultError() }
        return number.numberString + " (" + number.numberObjCType + ")"
    }

    private static func videoCodecScalar(_ value: HanlinMediaVideoCodecValue) throws -> String {
        switch value.kind {
        case .string:
            guard let text = value.stringValue, value.booleanValue == nil, value.number == nil,
                  value.unsupportedNativeTypeID == nil else { throw videoCodecResultError() }
            return text
        case .boolean:
            guard let flag = value.booleanValue, value.stringValue == nil, value.number == nil,
                  value.unsupportedNativeTypeID == nil else { throw videoCodecResultError() }
            return videoCodecBoolean(flag)
        case .number:
            guard let number = value.number, value.stringValue == nil, value.booleanValue == nil,
                  value.unsupportedNativeTypeID == nil else { throw videoCodecResultError() }
            return try videoCodecNativeNumber(number)
        case .unsupported:
            guard let typeID = value.unsupportedNativeTypeID, !typeID.isEmpty,
                  value.stringValue == nil, value.booleanValue == nil, value.number == nil else {
                throw videoCodecResultError()
            }
            return RuntimeL10n.appleNative("videoCodec.unprojectedValue") + ": " + typeID
        }
    }

    private static func videoCodecEncoderBlock(_ encoder: HanlinMediaVideoEncoder, index: Int,
        shortened: inout Bool) throws -> NativeUIBlock {
        guard !encoder.encoderID.isEmpty else { throw videoCodecResultError() }
        var fields = [videoCodecField("encoder-id", "videoCodec.encoderID", videoCodecPreview(encoder.encoderID, shortened: &shortened)),
            videoCodecField("codec", "videoCodec.codecType", String(encoder.codecType))]
        for (id, key, text) in [
            ("fourcc", "videoCodec.fourCC", encoder.fourCC),
            ("codec-name", "videoCodec.codecName", encoder.codecName),
            ("encoder-name", "videoCodec.encoderName", encoder.encoderName),
            ("display-name", "videoCodec.displayName", encoder.displayName)
        ] {
            if let text { fields.append(videoCodecField(id, key, videoCodecPreview(text, shortened: &shortened))) }
        }
        for (id, key, value) in [
            ("hardware-accelerated", "videoCodec.hardwareAccelerated", encoder.hardwareAccelerated),
            ("instance-limit", "videoCodec.hasInstanceLimit", encoder.hasInstanceLimit),
            ("frame-reordering", "videoCodec.frameReordering", encoder.supportsFrameReordering)
        ] {
            if let value { fields.append(videoCodecField(id, key, videoCodecBoolean(value))) }
        }
        for (id, key, value) in [
            ("gpu-registry", "videoCodec.gpuRegistry", encoder.gpuRegistryID),
            ("performance-rating", "videoCodec.performanceRating", encoder.performanceRating),
            ("quality-rating", "videoCodec.qualityRating", encoder.qualityRating)
        ] {
            if let value { fields.append(videoCodecField(id, key, videoCodecPreview(try videoCodecNativeNumber(value), shortened: &shortened))) }
        }
        var children: [NativeUIBlock] = []
        if let keys = encoder.supportedSelectionPropertyKeys {
            children.append(videoCodecKeyPreview(keys, id: "video-selection-\(index)",
                title: "videoCodec.selectionKeys", shortened: &shortened))
        }
        if !encoder.unprojectedNativeKeys.isEmpty {
            children.append(videoCodecKeyPreview(encoder.unprojectedNativeKeys,
                id: "video-unprojected-encoder-\(index)", title: "videoCodec.unprojectedKeys", shortened: &shortened))
        }
        return .init(id: "video-encoder-\(index)", type: .card,
            title: videoCodecPreview(encoder.displayName ?? encoder.encoderName ?? encoder.encoderID, shortened: &shortened),
            keyValues: fields,
            actions: [videoCodecCopy("video-encoder-copy-\(index)", "videoCodec.copyEncoder", encoder.encoderID),
                videoCodecCopy("video-codec-copy-\(index)", "videoCodec.copyCodec", String(encoder.codecType))],
            children: children, compactItemLimit: 4, allowsExpansion: true)
    }

    private static func videoCodecPropertyBlock(_ property: HanlinMediaVideoEncoderProperty, index: Int,
        shortened: inout Bool) throws -> NativeUIBlock {
        guard !property.key.isEmpty else { throw videoCodecResultError() }
        var fields: [NativeUIKeyValue] = []
        for (id, key, value) in [("native-type", "videoCodec.nativeType", property.nativeType),
                                ("access", "videoCodec.readWrite", property.readWriteStatus)] {
            if let value { fields.append(videoCodecField(id, key, videoCodecPreview(value, shortened: &shortened))) }
        }
        if let serialized = property.shouldBeSerialized {
            fields.append(videoCodecField("serialized", "videoCodec.serialized", videoCodecBoolean(serialized)))
        }
        var actions = [videoCodecCopy("video-property-copy-\(index)", "videoCodec.copyProperty", property.key)]
        for (id, key, value) in [("minimum", "videoCodec.minimum", property.minimum),
                                ("maximum", "videoCodec.maximum", property.maximum)] {
            if let value {
                let text = try videoCodecScalar(value)
                fields.append(videoCodecField(id, key, videoCodecPreview(text, shortened: &shortened)))
                actions.append(videoCodecCopy("video-property-\(id)-copy-\(index)", "videoCodec.copyValue", text))
            }
        }
        var children: [NativeUIBlock] = []
        if let supported = property.supportedValues {
            fields += [videoCodecField("supported-count", "videoCodec.supportedValueCount", String(supported.count)),
                videoCodecField("supported-preview-count", "videoCodec.previewCount", String(min(supported.count, videoCodecMetadataPreviewCount)))]
            for (position, value) in supported.prefix(videoCodecMetadataPreviewCount).enumerated() {
                let text = try videoCodecScalar(value)
                children.append(.init(id: "video-property-value-\(index)-\(position)", type: .text,
                    title: RuntimeL10n.appleNative("videoCodec.supportedValue"),
                    body: videoCodecPreview(text, shortened: &shortened),
                    actions: [videoCodecCopy("video-property-value-copy-\(index)-\(position)", "videoCodec.copyValue", text)],
                    allowsExpansion: true))
            }
        }
        if !property.unprojectedNativeKeys.isEmpty {
            children.append(videoCodecKeyPreview(property.unprojectedNativeKeys,
                id: "video-unprojected-property-\(index)", title: "videoCodec.unprojectedKeys", shortened: &shortened))
        }
        return .init(id: "video-property-\(index)", type: .card,
            title: videoCodecPreview(property.key, shortened: &shortened),
            body: property.documentation.map { videoCodecPreview($0, shortened: &shortened) },
            keyValues: fields, actions: actions, children: children, compactItemLimit: 4, allowsExpansion: true)
    }

    private static func videoCodecKeyPreview(_ keys: [String], id: String, title: String,
        shortened: inout Bool) -> NativeUIBlock {
        let values = keys.prefix(videoCodecMetadataPreviewCount).map { videoCodecPreview($0, shortened: &shortened) }
        return .init(id: id, type: .text, title: RuntimeL10n.appleNative(title),
            body: values.joined(separator: "\n"),
            keyValues: [videoCodecField("key-count", "videoCodec.returnedCount", String(keys.count)),
                videoCodecField("key-preview-count", "videoCodec.previewCount", String(values.count))],
            allowsExpansion: true)
    }
}
