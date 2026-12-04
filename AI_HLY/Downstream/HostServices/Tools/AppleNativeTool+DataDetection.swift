import Foundation
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var dataDetectionToolDescription: String {
        "Detect dates, addresses, links, phone numbers and transit information in bounded supplied text using Apple's original NSDataDetector. Use dataDetection.capabilities or dataDetection.detect. No attachment, path, grant, locale override or reference date is accepted. Preserve Apple's actual matched text, absolute UTF16 ranges and optional native URL/date/timezone/duration/components. Offset counts native matches, not text characters. Native defaults apply to omitted types, limit and maximumResultBytes. hasMore reports an observed unreturned match, never a total. If an output-byte stop returns no matches and leaves nextOffset unchanged, increase maximumResultBytes or narrow the source range before retrying. Detection and its result cards do not open links, dial numbers, create calendar entries or perform navigation."
    }

    static var dataDetectionComposer: HanlinComposerConfiguration {
        .init(panels: [.init(id: "data-detection-options", title: RuntimeL10n.appleNative("Data detection settings"), fields: [
            .init(key: "checkingType", title: RuntimeL10n.appleNative("Find in the text"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                    .init(id: "all", title: RuntimeL10n.appleNative("All supported types"))
                ] + HanlinDataDetectionType.allCases.map {
                    .init(id: $0.rawValue, title: dataDetectionTypeTitle($0))
                }),
            .init(key: "limit", title: RuntimeL10n.appleNative("Matches per page"), kind: .number,
                minimum: 1, maximum: Double(HanlinDataDetectionRequest.maximumMatchLimit)),
            .init(key: "offset", title: RuntimeL10n.appleNative("Skip native matches"), kind: .number, minimum: 0),
            .init(key: "maximumResultBytes", title: RuntimeL10n.appleNative("Maximum result bytes"), kind: .number,
                minimum: Double(HanlinDataDetectionRequest.minimumOutputBytes),
                maximum: Double(HanlinDataDetectionRequest.maximumOutputBytes))
        ])])
    }

    static func validateDataDetectionInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, inputCount: Int) throws {
        let data = try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded)
        _ = try HanlinAppleDataDetectionHostRequest.decode(operationID: operationID,
            parametersJSON: String(decoding: data, as: UTF8.self), inputCount: inputCount)
    }

    static func applyDataDetectionComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard operationID.hasPrefix("dataDetection."),
              let operation = HanlinDataDetectionOperation(rawValue:
                String(operationID.dropFirst("dataDetection.".count))) else {
            throw HanlinHostServiceError.invalidRequest("This operation does not use data detection settings.")
        }
        // A passive capability query never inherits scan controls from Composer.
        if operation == .capabilities { return }
        guard dataDetectionComposer.validationIssues(for: .object(configuration)).isEmpty else {
            throw HanlinHostServiceError.invalidRequest("Select valid data detection settings.")
        }
        var candidate = parameters
        if case let .string(selection) = configuration["checkingType"], selection != "model" {
            let selected: [HanlinDataDetectionType]
            if selection == "all" { selected = HanlinDataDetectionType.allCases }
            else if let type = HanlinDataDetectionType(rawValue: selection) { selected = [type] }
            else { throw HanlinHostServiceError.invalidRequest("Select a supported data detection type.") }
            candidate["types"] = .array(selected.map { .string($0.rawValue) })
        }
        for key in ["limit", "offset", "maximumResultBytes"] {
            if let value = configuration[key], value != .null { candidate[key] = value }
        }
        // Original request decoding enforces integer and native range limits.
        // Publish all overrides together only after that canonical validation.
        try validateDataDetectionInputs(operationID: operationID, parameters: candidate, inputCount: 0)
        parameters = candidate
    }

    /// Decode the bounded original DTO off the UI actor. No alternate JSON/date
    /// codec, source attachment read, native detection or URL action is added.
    nonisolated static func dataDetectionDecodedResult(_ json: String) throws -> HanlinDataDetectionResult {
        try Task.checkCancellation()
        guard json.utf8.count <= HanlinDataDetectionRequest.maximumOutputBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("data_detection_presentation: result_byte_limit")
        }
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinDataDetectionResult.self, from: Data(json.utf8))
        try validateDataDetectionResult(result)
        try Task.checkCancellation()
        return result
    }

    func dataDetectionResultBlocks(json: String, context: NativeToolExecutionContext) async throws -> [NativeUIBlock] {
        try Task.checkCancellation()
        let decode = Task.detached(priority: .userInitiated) {
            try Self.dataDetectionDecodedResult(json)
        }
        let result = try await withTaskCancellationHandler {
            try await decode.value
        } onCancel: {
            decode.cancel()
        }
        try Task.checkCancellation()
        return try Self.dataDetectionPresentationBlocks(result, locale: Locale(identifier: context.localeIdentifier))
    }

    static let dataDetectionPreviewLimit = 50
    private static let dataDetectionValuePreviewLimit = 2_048
    private static let dataDetectionComponentPreviewLimit = 32

    static func dataDetectionPresentationBlocks(_ result: HanlinDataDetectionResult,
        locale: Locale = .current) throws -> [NativeUIBlock] {
        try validateDataDetectionResult(result)
        if let capability = result.capabilities {
            return [.init(id: "data-detection-capabilities", type: .card,
                title: RuntimeL10n.appleNative("Data detection"),
                subtitle: RuntimeL10n.appleNative("Supported text detection"),
                body: RuntimeL10n.appleNative("Detected values are returned for review. Nothing is opened automatically."),
                systemImage: "text.magnifyingglass", keyValues: [
                    .init(id: "checking-types", key: RuntimeL10n.appleNative("Supported result types"),
                        value: capability.checkingTypes.map(dataDetectionTypeTitle).joined(separator: ", ")),
                    .init(id: "maximum-text", key: RuntimeL10n.appleNative("Maximum text length (UTF-16)"),
                        value: String(capability.maximumTextUTF16Count)),
                    .init(id: "maximum-matches", key: RuntimeL10n.appleNative("Maximum matches per page"),
                        value: String(capability.maximumMatchLimit)),
                    .init(id: "maximum-output", key: RuntimeL10n.appleNative("Maximum result bytes"),
                        value: String(capability.maximumOutputBytes))
                ], compactItemLimit: 4, allowsExpansion: true)]
        }
        // Admission above established these required detect fields.
        guard let offset = result.offset, let hasMore = result.hasMore else {
            throw HanlinAppleDeviceServiceError.invalidRequest("data_detection_presentation: missing_page")
        }
        let shown = Array(result.matches.prefix(dataDetectionPreviewLimit))
        let children = try shown.enumerated().map { index, match in
            try dataDetectionMatchBlock(match, pageIndex: offset + index, locale: locale)
        }
        var fields: [NativeUIKeyValue] = [
            .init(id: "returned-matches", key: RuntimeL10n.appleNative("Matches in this page"), value: String(result.matches.count)),
            .init(id: "page-offset", key: RuntimeL10n.appleNative("Skipped native matches"), value: String(offset))
        ]
        if let types = result.checkingTypes {
            fields.append(.init(id: "checking-types", key: RuntimeL10n.appleNative("Requested result types"),
                value: types.map(dataDetectionTypeTitle).joined(separator: ", ")))
        }
        var notes: [String] = []
        if result.matches.count > shown.count {
            notes.append(String(format: RuntimeL10n.appleNative("Showing %lld of %lld matches returned in this page."),
                locale: locale, Int64(shown.count), Int64(result.matches.count)))
        }
        var actions: [NativeUIAction] = []
        if let next = result.nextOffset {
            fields.append(.init(id: "next-offset", key: RuntimeL10n.appleNative("Next match offset"), value: String(next)))
            actions.append(dataDetectionCopy(String(next), id: "copy-next-offset", title: "Copy next match offset"))
        }
        let message: String
        if hasMore && result.matches.isEmpty {
            message = "The first remaining match does not fit the output budget. Increase the budget or choose a smaller text range before requesting this page again."
        } else if hasMore {
            message = "More native matches were observed. Request the next page with the returned match offset."
        } else if result.matches.isEmpty {
            message = "No matches were returned for this page."
        } else {
            message = "Native text detection completed for this page."
        }
        if result.stopReason == .outputBytes {
            notes.append(RuntimeL10n.appleNative("This page stopped at the output byte limit. The total number of native matches is unknown."))
        } else if result.stopReason == .matchLimit {
            notes.append(RuntimeL10n.appleNative("This page stopped at the match limit. The total number of native matches is unknown."))
        }
        return [.init(id: "data-detection-result", type: .card, title: RuntimeL10n.appleNative("Data detection"),
            body: RuntimeL10n.appleNative(message), footnote: notes.isEmpty ? nil : notes.joined(separator: "\n"),
            systemImage: "text.magnifyingglass", keyValues: fields, actions: actions, children: children,
            compactItemLimit: 4, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
    }

    private static func dataDetectionMatchBlock(_ match: HanlinDataDetectionMatch, pageIndex: Int,
        locale: Locale) throws -> NativeUIBlock {
        var shortened = false
        func preview(_ value: String) -> String {
            let prefix = value.prefix(dataDetectionValuePreviewLimit)
            guard prefix.endIndex != value.endIndex else { return value }
            shortened = true
            return String(prefix) + "…"
        }
        let id = "data-detection-match-\(pageIndex)"
        var fields: [NativeUIKeyValue] = [
            .init(id: "matched-text", key: RuntimeL10n.appleNative("Matched text"), value: preview(match.text)),
            .init(id: "range-location", key: RuntimeL10n.appleNative("Source start (UTF-16)"), value: String(match.rangeUTF16.location)),
            .init(id: "range-length", key: RuntimeL10n.appleNative("Source length (UTF-16)"), value: String(match.rangeUTF16.length))
        ]
        var actions = [dataDetectionCopy(match.text, id: id + "-copy-text", title: "Copy matched text"),
            dataDetectionCopy("location=\(match.rangeUTF16.location); length=\(match.rangeUTF16.length); encoding=utf16",
                id: id + "-copy-range", title: "Copy source range")]
        func add(_ value: String?, fieldID: String, label: String, copyTitle: String) {
            guard let value else { return }
            fields.append(.init(id: fieldID, key: RuntimeL10n.appleNative(label), value: preview(value)))
            actions.append(dataDetectionCopy(value, id: id + "-copy-" + fieldID, title: copyTitle))
        }
        add(match.url?.absoluteString, fieldID: "native-url", label: "Detected URL", copyTitle: "Copy detected URL")
        if let date = match.date {
            // Reuse the production DTO formatter, including submillisecond Date
            // precision. UTC text is labelled explicitly; native time zone stays
            // separate and absent when Apple did not return one.
            let text = try JSONDecoder().decode(String.self, from: HanlinAppleJSONValueTransport.encodedDTOData(date))
            add(text, fieldID: "native-date", label: "Date and time (UTC)", copyTitle: "Copy exact detected date")
        }
        add(match.timeZoneIdentifier, fieldID: "native-time-zone", label: "Detected time zone", copyTitle: "Copy detected time zone")
        if let duration = match.durationSeconds {
            add(String(duration), fieldID: "native-duration", label: "Detected duration (seconds)", copyTitle: "Copy detected duration")
        }
        add(match.phoneNumber, fieldID: "native-phone", label: "Detected phone number", copyTitle: "Copy detected phone number")
        let componentKeys = (match.components ?? [:]).keys.sorted()
        for key in componentKeys.prefix(dataDetectionComponentPreviewLimit) {
            guard let value = match.components?[key] else { continue }
            fields.append(.init(id: "component-" + key, key: key, value: preview(value)))
            actions.append(dataDetectionCopy(value, id: id + "-copy-component-" + key, title: "Copy detected component"))
        }
        var notes: [String] = []
        if shortened {
            notes.append(RuntimeL10n.appleNative("Long values are shortened in this preview. Copy preserves the complete returned value."))
        }
        if componentKeys.count > dataDetectionComponentPreviewLimit {
            notes.append(String(format: RuntimeL10n.appleNative("Showing %lld of %lld native components."), locale: locale,
                Int64(dataDetectionComponentPreviewLimit), Int64(componentKeys.count)))
        }
        // Deliberately leave block/item/action URL targets nil. The original
        // renderer synthesizes Open for an item.url, even without an action.
        return .init(id: id, type: .keyValueList, title: dataDetectionTypeTitle(match.type),
            footnote: notes.isEmpty ? nil : notes.joined(separator: "\n"),
            keyValues: fields, actions: actions, compactItemLimit: 3, allowsExpansion: true)
    }

    private static func dataDetectionTypeTitle(_ type: HanlinDataDetectionType) -> String {
        RuntimeL10n.appleNative("dataDetection.type." + type.rawValue)
    }

    private static func dataDetectionCopy(_ value: String, id: String, title: String) -> NativeUIAction {
        .init(id: id, type: .copyText, title: RuntimeL10n.appleNative(title), systemImage: "doc.on.doc", text: value)
    }

    private nonisolated static func validateDataDetectionResult(_ result: HanlinDataDetectionResult) throws {
        func invalid() -> HanlinAppleDeviceServiceError {
            .invalidRequest("data_detection_presentation: incomplete_or_inconsistent_native_result")
        }
        switch result.operation {
        case .capabilities:
            guard result.capabilities != nil, result.matches.isEmpty, result.inputUTF16Length == nil,
                  result.searchedRangeUTF16 == nil, result.checkingTypes == nil, result.offset == nil,
                  result.limit == nil, result.maximumResultBytes == nil, result.hasMore == nil,
                  result.nextOffset == nil, result.stopReason == nil else { throw invalid() }
        case .detect:
            guard result.capabilities == nil,
                  let inputLength = result.inputUTF16Length, (0...HanlinDataDetectionRequest.maximumTextUTF16Count).contains(inputLength),
                  let range = result.searchedRangeUTF16,
                  range.location >= 0, range.location <= inputLength,
                  range.length >= 0, range.length <= inputLength - range.location,
                  let types = result.checkingTypes, !types.isEmpty, Set(types).count == types.count,
                  let offset = result.offset, offset >= 0,
                  let limit = result.limit, (1...HanlinDataDetectionRequest.maximumMatchLimit).contains(limit),
                  let bytes = result.maximumResultBytes,
                  (HanlinDataDetectionRequest.minimumOutputBytes...HanlinDataDetectionRequest.maximumOutputBytes).contains(bytes),
                  let hasMore = result.hasMore, result.matches.count <= limit else { throw invalid() }
            let (next, overflow) = offset.addingReportingOverflow(result.matches.count)
            guard !overflow else { throw invalid() }
            if hasMore {
                guard result.nextOffset == next, result.stopReason != nil else { throw invalid() }
                if result.stopReason == .matchLimit, result.matches.count != limit { throw invalid() }
            } else if result.nextOffset != nil || result.stopReason != nil { throw invalid() }
            let rangeEnd = range.location + range.length
            for match in result.matches {
                guard types.contains(match.type), match.rangeUTF16.location >= range.location,
                      match.rangeUTF16.location <= rangeEnd, match.rangeUTF16.length >= 0,
                      match.rangeUTF16.length <= rangeEnd - match.rangeUTF16.location,
                      match.text.utf16.count == match.rangeUTF16.length,
                      match.date?.timeIntervalSinceReferenceDate.isFinite ?? true,
                      match.durationSeconds?.isFinite ?? true else { throw invalid() }
            }
        }
    }
}
