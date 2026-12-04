import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Original native contracts are checked before resolving any attachment lease.
struct HanlinAppleDiscoveryInputs {
    enum Family: String {
        case music, shazam, tabular
        case musicUnderstanding = "music_understanding"
        case mediaIntelligence = "media_intelligence"
        case imageEditing = "image"
    }
    static func validateAppleAudioAnalysisInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachment: HanlinJSONValue?) throws -> [String] {
        let handles = try appleDiscoveryHandles(attachment.map { .array([$0]) })
        let family = String(operationID.prefix { $0 != "." })
        let json = try appleDiscoveryParameters(operationID: operationID, family: family, parameters: parameters)
        switch family {
        case "shazam":
            _ = try HanlinShazamRequest.decode(json, externalAudioProvided: !handles.isEmpty)
        case "music_understanding":
            _ = try HanlinMusicUnderstandingRequest.decode(json, externalAudioProvided: !handles.isEmpty)
        default:
            throw HanlinContractError.invalidSchema(reason: "This operation does not accept the audio attachment channel.")
        }
        return handles
    }

    static func validateAppleVideoAnalysisInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachment: HanlinJSONValue?) throws -> [String] {
        let handles = try appleDiscoveryHandles(attachment.map { .array([$0]) })
        let json = try appleDiscoveryParameters(operationID: operationID, family: "media_intelligence", parameters: parameters)
        _ = try HanlinMediaIntelligenceRequest.decode(json, externalVideoProvided: !handles.isEmpty)
        return handles
    }

    static func validateImageEditingInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, primary: HanlinJSONValue?,
        overlays: HanlinJSONValue?) throws -> [String] {
        let image = try appleDiscoveryHandles(primary.map { .array([$0]) })
        let overlay = try appleDiscoveryHandles(overlays)
        let json = try appleDiscoveryParameters(operationID: operationID, family: "image", parameters: parameters)
        _ = try HanlinImageOperationRequest.decode(json, externalImageProvided: !image.isEmpty,
            externalOverlayCount: overlay.count)
        return image + overlay
    }


    static func validateTabularInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachments: HanlinJSONValue?) throws -> [String] {
        let handles = try appleDiscoveryHandles(attachments)
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        _ = try HanlinAppleTabularHostRequest.decode(operationID: operationID,
            parametersJSON: json, inputCount: handles.count)
        return handles
    }

    static func tabularComposer(localize: (String) -> String = { $0 }) -> HanlinComposerConfiguration {
        let booleanChoices: [HanlinComposerOption] = [
            .init(id: "model", title: localize("From your message")),
            .init(id: "true", title: localize("Yes")),
            .init(id: "false", title: localize("No"))
        ]
        return .init(panels: [.init(id: "tabular-options", title: localize("Table settings"), fields: [
            .init(key: "rowLimit", title: localize("Preview row limit"), kind: .number,
                minimum: 1, maximum: Double(HanlinTabularLimits.maximumPreviewRows)),
            .init(key: "ascending", title: localize("Sort ascending"), kind: .choice,
                defaultValue: .string("model"), options: booleanChoices),
            .init(key: "inputHasHeader", title: localize("First CSV has a header row"), kind: .choice,
                defaultValue: .string("model"), options: booleanChoices),
            .init(key: "inputDelimiter", title: localize("First CSV delimiter"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: localize("From your message")),
                    .init(id: "comma", title: localize("Comma")),
                    .init(id: "semicolon", title: localize("Semicolon")),
                    .init(id: "tab", title: localize("Tab")),
                    .init(id: "pipe", title: localize("Vertical bar"))
                ]),
            .init(key: "rightHasHeader", title: localize("Second CSV has a header row"), kind: .choice,
                defaultValue: .string("model"), options: booleanChoices),
            .init(key: "rightDelimiter", title: localize("Second CSV delimiter"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: localize("From your message")),
                    .init(id: "comma", title: localize("Comma")),
                    .init(id: "semicolon", title: localize("Semicolon")),
                    .init(id: "tab", title: localize("Tab")),
                    .init(id: "pipe", title: localize("Vertical bar"))
                ])
        ])])
    }

    static func applyTabularComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard operationID.hasPrefix("tabular."),
              let operation = HanlinTabularOperation(rawValue: String(operationID.dropFirst("tabular.".count))) else {
            throw HanlinContractError.invalidSchema(reason: "The operation does not belong to table settings.")
        }
        if operation == .capabilities { return }
        func configuredBoolean(_ key: String) throws -> HanlinJSONValue? {
            guard let value = configuration[key], value != .string("model") else { return nil }
            switch value {
            case .string("true"): return .bool(true)
            case .string("false"): return .bool(false)
            default:
                throw HanlinContractError.invalidSchema(reason: "Choose From your message, Yes or No for table settings.")
            }
        }
        if let limit = configuration["rowLimit"] { parameters["rowLimit"] = limit }
        if operation == .sort, let ascending = try configuredBoolean("ascending") { parameters["ascending"] = ascending }
        let delimiters = ["comma": ",", "semicolon": ";", "tab": "\t", "pipe": "|"]
        for (sourceKey, headerKey, delimiterKey) in [
            ("input", "inputHasHeader", "inputDelimiter"),
            ("right", "rightHasHeader", "rightDelimiter")
        ] where sourceKey == "input" || operation == .join {
            let header = try configuredBoolean(headerKey)
            let delimiter = configuration[delimiterKey]
            guard header != nil || (delimiter != nil && delimiter != .string("model")) else { continue }
            guard case var .object(source) = parameters[sourceKey] ?? .object([:]),
                  source["table"] == nil,
                  case var .object(options) = source["csvOptions"] ?? .object([:]) else {
                throw HanlinContractError.invalidSchema(reason: "CSV settings require a CSV input object.")
            }
            if let header { options["hasHeaderRow"] = header }
            if let delimiter, delimiter != .string("model") {
                guard case let .string(choice) = delimiter, let value = delimiters[choice] else {
                    throw HanlinContractError.invalidSchema(reason: "Select an available CSV delimiter.")
                }
                options["delimiter"] = .string(value)
            }
            source["csvOptions"] = .object(options)
            parameters[sourceKey] = .object(source)
        }
    }

    private static func appleDiscoveryHandles(_ input: HanlinJSONValue?) throws -> [String] {
        guard let input else { return [] }
        guard case let .array(values) = input else {
            throw HanlinContractError.invalidSchema(reason: "Attachment handles must be an ordered array.")
        }
        return try values.map { value in
            guard case let .string(handle) = value,
                  !handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinContractError.invalidSchema(reason: "Choose a nonempty authorized attachment handle.")
            }
            return handle
        }
    }

    private static func appleDiscoveryParameters(operationID: String, family: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> String {
        let prefix = family + "."
        guard operationID.hasPrefix(prefix) else {
            throw HanlinContractError.invalidSchema(reason: "The native operation does not belong to this tool.")
        }
        let operation = String(operationID.dropFirst(prefix.count))
        var effective = parameters
        if let supplied = effective["operation"], supplied != .string(operation) {
            throw HanlinContractError.invalidSchema(reason: "Apple operationID and operation parameter disagree.")
        }
        effective["operation"] = .string(operation)
        return String(decoding: try HanlinJSONValue.object(effective).canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    static func musicDiscoveryComposer(localize: (String) -> String = { $0 }) -> HanlinComposerConfiguration {
        .init(panels: [.init(id: "music-options", title: localize("Music settings"), fields: [
            .init(key: "term", title: localize("Search"), kind: .text),
            .init(key: "limit", title: localize("Requested result count"), kind: .number, minimum: 1),
            .init(key: "offset", title: localize("Start offset"), kind: .number, minimum: 0),
            .init(key: "downloadedOnly", title: localize("Downloaded items only"), kind: .toggle)
        ])])
    }

    static func shazamDiscoveryComposer(localize: (String) -> String = { $0 }) -> HanlinComposerConfiguration {
        .init(panels: [.init(id: "recognition-options", title: localize("Music recognition"), fields: [
            .init(key: "catalog", title: localize("Audio catalog"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: localize("From your message")),
                    .init(id: "custom", title: localize("Provided custom catalog")),
                    .init(id: "shazam", title: localize("Apple Shazam catalog"))
                ]),
            .init(key: "timeoutSeconds", title: localize("Recognition timeout"), kind: .duration, minimum: 0.001)
        ])])
    }

    static func musicUnderstandingComposer(localize: (String) -> String = { $0 }) -> HanlinComposerConfiguration {
        .init(panels: [.init(id: "music-analysis", title: localize("Music analysis"), fields: [
            .init(key: "analyses", title: localize("Selected analyses"), kind: .multiChoice, options: [
                .init(id: "instrument_activity", title: localize("Instrument activity")),
                .init(id: "loudness", title: localize("Loudness")),
                .init(id: "pace", title: localize("Pace")),
                .init(id: "rhythm", title: localize("Rhythm")),
                .init(id: "structure", title: localize("Structure")),
                .init(id: "key", title: localize("Musical key"))
            ])
        ])])
    }

    static func imageEditingComposer(localize: (String) -> String = { $0 }) -> HanlinComposerConfiguration {
        .init(panels: [.init(id: "image-editing", title: localize("Image settings"), fields: [
            .init(key: "typeIdentifier", title: localize("Output format"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: localize("From your message")),
                    .init(id: "public.png", title: "PNG"),
                    .init(id: "public.jpeg", title: "JPEG"),
                    .init(id: "public.heic", title: "HEIC")
                ]),
            .init(key: "compressionQuality", title: localize("Compression quality"), kind: .number, minimum: 0, maximum: 1),
            .init(key: "maximumPixelCount", title: localize("Maximum image pixels"), kind: .number, minimum: 1),
            .init(key: "preserveSource", title: localize("Preserve source metadata"), kind: .toggle),
            .init(key: "removeLocation", title: localize("Remove location metadata"), kind: .toggle)
        ])])
    }

    static func applyAppleDiscoveryComposer(family: Family, configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard operationID.hasPrefix(family.rawValue + ".") else {
            throw HanlinContractError.invalidSchema(reason: "The operation does not belong to this configuration.")
        }
        if family == .tabular {
            try applyTabularComposer(configuration: configuration, operationID: operationID, parameters: &parameters)
            return
        }
        let action = String(operationID.dropFirst(family.rawValue.count + 1))
        if family == .music, let operation = HanlinMusicOperation(rawValue: action) {
            for key in ["term", "limit", "offset", "downloadedOnly"] where operation.requestKeys.contains(key) {
                if let value = configuration[key] {
                    if case let .string(text) = value, text.isEmpty { continue }
                    parameters[key] = value
                }
            }
        }
        if family == .shazam, let operation = HanlinShazamOperation(rawValue: action) {
            for key in ["catalog", "timeoutSeconds"] where operation.requestKeys.contains(key) {
                if let value = configuration[key] {
                    if value == .string("model") { continue }
                    parameters[key] = value
                }
            }
        }
        if family == .musicUnderstanding, action == "analyze" {
            if let analyses = configuration["analyses"] { parameters["analyses"] = analyses }
        }
        if family == .imageEditing, let operation = HanlinImageOperation(rawValue: action) {
            if operation.requestKeys.contains("maximumPixelCount"), let value = configuration["maximumPixelCount"] {
                parameters["maximumPixelCount"] = value
            }
            if operation.requestKeys.contains("encoding"),
               configuration["compressionQuality"] != nil ||
                (configuration["typeIdentifier"] != nil && configuration["typeIdentifier"] != .string("model")) {
                guard case var .object(encoding) = parameters["encoding"] ?? .object([:]) else {
                    throw HanlinContractError.invalidSchema(reason: "Image encoding must be an object.")
                }
                for key in ["typeIdentifier", "compressionQuality"] {
                    if let value = configuration[key], value != .string("model") { encoding[key] = value }
                }
                parameters["encoding"] = .object(encoding)
            }
            if operation.requestKeys.contains("metadata"),
               configuration["preserveSource"] != nil || configuration["removeLocation"] != nil {
                guard case var .object(metadata) = parameters["metadata"] ?? .object([:]) else {
                    throw HanlinContractError.invalidSchema(reason: "Image metadata changes must be an object.")
                }
                for key in ["preserveSource", "removeLocation"] {
                    if let value = configuration[key] { metadata[key] = value }
                }
                parameters["metadata"] = .object(metadata)
            }
        }
    }
}

// The original application wrapper keeps its existing entry points. The shared
// value/contract boundary above executes directly in native contract tests.
#if os(iOS)
import HanlinLocalization

extension AppleNativeTool {
    static func validateAppleAudioAnalysisInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachment: HanlinJSONValue?) throws -> [String] {
        try HanlinAppleDiscoveryInputs.validateAppleAudioAnalysisInputs(
            operationID: operationID, parameters: parameters, attachment: attachment)
    }

    static func validateAppleVideoAnalysisInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachment: HanlinJSONValue?) throws -> [String] {
        try HanlinAppleDiscoveryInputs.validateAppleVideoAnalysisInputs(
            operationID: operationID, parameters: parameters, attachment: attachment)
    }

    static func validateImageEditingInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, primary: HanlinJSONValue?,
        overlays: HanlinJSONValue?) throws -> [String] {
        try HanlinAppleDiscoveryInputs.validateImageEditingInputs(
            operationID: operationID, parameters: parameters, primary: primary, overlays: overlays)
    }

    static var musicDiscoveryComposer: HanlinComposerConfiguration {
        HanlinAppleDiscoveryInputs.musicDiscoveryComposer(localize: RuntimeL10n.appleNative)
    }
    static var shazamDiscoveryComposer: HanlinComposerConfiguration {
        HanlinAppleDiscoveryInputs.shazamDiscoveryComposer(localize: RuntimeL10n.appleNative)
    }
    static var musicUnderstandingComposer: HanlinComposerConfiguration {
        HanlinAppleDiscoveryInputs.musicUnderstandingComposer(localize: RuntimeL10n.appleNative)
    }
    static var tabularComposer: HanlinComposerConfiguration {
        HanlinAppleDiscoveryInputs.tabularComposer(localize: RuntimeL10n.appleNative)
    }
    static var imageEditingComposer: HanlinComposerConfiguration {
        HanlinAppleDiscoveryInputs.imageEditingComposer(localize: RuntimeL10n.appleNative)
    }

    static func applyAppleDiscoveryComposer(kind: Kind, configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        let family: HanlinAppleDiscoveryInputs.Family
        switch kind {
        case .music: family = .music
        case .shazam: family = .shazam
        case .musicUnderstanding: family = .musicUnderstanding
        case .mediaIntelligence: family = .mediaIntelligence
        case .imageEditing: family = .imageEditing
        case .tabular: family = .tabular
        default: return
        }
        try HanlinAppleDiscoveryInputs.applyAppleDiscoveryComposer(
            family: family, configuration: configuration, operationID: operationID, parameters: &parameters)
    }
}
#endif
