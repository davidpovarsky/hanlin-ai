import Foundation
import Testing
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor DataDetectionAttachmentReadProbe {
    var reads = 0
    func read() -> Data { reads += 1; return Data([1]) }
}

@MainActor
@Suite("Original DataDetection Tool and Composer presentation")
struct HanlinAppleDataDetectionToolIntegrationTests {
    @Test func originalNativeLinksKeepActualTextRangesAndCopyValues() async throws {
        let text = "שלום 🌍 https://example.com/hanlin?x=1 and https://example.org/end"
        var request = HanlinDataDetectionRequest(operation: .detect)
        request.text = text
        request.types = [.link]
        let native = try await HanlinAppleDataDetectionService().execute(request)
        #expect(!native.matches.isEmpty)
        let wire = try HanlinAppleJSONValueTransport.encodedDTOData(native)
        let decoded = try AppleNativeTool.dataDetectionDecodedResult(String(decoding: wire, as: UTF8.self))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(decoded).first)
        #expect(card.children.count == native.matches.count)
        for (block, match) in zip(card.children, native.matches) {
            #expect(block.keyValues.first { $0.id == "matched-text" }?.value == match.text)
            #expect(block.keyValues.first { $0.id == "range-location" }?.value == String(match.rangeUTF16.location))
            #expect(block.keyValues.first { $0.id == "range-length" }?.value == String(match.rangeUTF16.length))
            #expect(block.actions.contains { $0.text == match.url?.absoluteString && $0.type == .copyText })
            #expect(String(text[try match.rangeUTF16.range(in: text)]) == match.text)
        }
        assertCopyOnly([card])
    }

    @Test func originalPassiveCapabilitiesRenderWithoutScanOrAction() async throws {
        let native = try await HanlinAppleDataDetectionService().execute(.init(operation: .capabilities))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(native).first)
        #expect(card.id == "data-detection-capabilities")
        #expect(card.children.isEmpty && card.actions.isEmpty)
        #expect(card.keyValues.first { $0.id == "maximum-matches" }?.value ==
            String(HanlinDataDetectionRequest.maximumMatchLimit))
        assertCopyOnly([card])
    }

    @Test func nativeDatePrecisionTimeZoneZeroDurationAndComponentsRemainSeparate() throws {
        // Explicit wire/projection fixture, not a claim of native recognition
        // of these invented phrases or a new native time-zone interpretation.
        let fields = page([
            match("date", text: "native date", extra: ["date": "2026-12-04T08:00:00.125456789Z",
                "timeZoneIdentifier": "Asia/Jerusalem", "durationSeconds": 0]),
            match("address", text: "כתובת", location: 30, extra: ["components": ["City": "ירושלים", "ZIP": "00123"]]),
            match("transit_information", text: "AA 123", location: 50, extra: ["components": ["Airline": "AA", "Flight": "123"]])
        ])
        let result = try decode(fields)
        let date = try #require(result.matches.first?.date)
        let exact = try JSONDecoder().decode(String.self, from: HanlinAppleJSONValueTransport.encodedDTOData(date))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first)
        let dateCard = card.children[0]
        #expect(exact.contains(".125"))
        #expect(dateCard.actions.contains { $0.text == exact })
        #expect(dateCard.keyValues.first { $0.id == "native-date" }?.value == exact)
        #expect(dateCard.keyValues.first { $0.id == "native-time-zone" }?.value == "Asia/Jerusalem")
        #expect(dateCard.keyValues.first { $0.id == "native-duration" }?.value == "0.0")
        #expect(card.children[1].keyValues.contains { $0.key == "ZIP" && $0.value == "00123" })
        #expect(card.children[2].keyValues.contains { $0.key == "Flight" && $0.value == "123" })
        assertCopyOnly([card])
    }

    @Test(arguments: HanlinDataDetectionType.allCases)
    func missingNativeMetadataDoesNotCreateValuesOrTargets(_ type: HanlinDataDetectionType) throws {
        let result = try decode(page([match(type.rawValue, text: "טקסט 🌍")]))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first?.children.first)
        #expect(card.keyValues.count == 3)
        #expect(card.actions.count == 2)
        #expect(card.keyValues.first { $0.id == "range-length" }?.value == String("טקסט 🌍".utf16.count))
        #expect(!card.keyValues.contains { $0.id.hasPrefix("native-") })
        assertCopyOnly([card])
    }

    @Test(arguments: ["https://example.com/a?b=c", "http://example.com", "mailto:review@example.com", "javascript:alert(1)", "file:///tmp/not-a-grant"])
    func returnedURLsStayCopyTextAndNeverBecomeRendererNavigation(_ raw: String) throws {
        let result = try decode(page([match("link", text: "native link", extra: ["url": raw])]))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first?.children.first)
        let returned = try #require(result.matches.first?.url?.absoluteString)
        #expect(card.actions.contains { $0.text == returned && $0.type == .copyText })
        assertCopyOnly([card])
    }

    @Test(arguments: [0, 7])
    func emptyPageIsAnEmptyFindingAtItsActualOffset(_ offset: Int) throws {
        let result = try decode(page([], offset: offset))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first)
        #expect(card.children.isEmpty && card.actions.isEmpty)
        #expect(card.body == RuntimeL10n.appleNative("No matches were returned for this page."))
        #expect(card.keyValues.first { $0.id == "returned-matches" }?.value == "0")
        #expect(card.keyValues.first { $0.id == "page-offset" }?.value == String(offset))
        #expect(!card.keyValues.contains { $0.id == "next-offset" })
    }

    @Test(arguments: ["match_limit", "output_bytes"])
    func partialPagePreservesNativeCursorWithoutInventingTotal(_ reason: String) throws {
        let result = try decode(page([match("link", text: "native")], offset: 3,
            hasMore: true, stopReason: reason, limit: 1))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first)
        #expect(card.keyValues.first { $0.id == "returned-matches" }?.value == "1")
        #expect(card.keyValues.first { $0.id == "next-offset" }?.value == "4")
        #expect(card.children.first?.id == "data-detection-match-3")
        #expect(card.footnote?.isEmpty == false)
        #expect(card.actions.count == 1 && card.actions.first?.text == "4")
        #expect(!card.keyValues.contains { $0.id == "total-matches" })
        assertCopyOnly([card])
    }

    @Test func byteBudgetWithNoProgressDoesNotClaimNoMatchesOrPromiseSameBudgetRetry() throws {
        let result = try decode(page([], offset: 9, hasMore: true, stopReason: "output_bytes"))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first)
        #expect(card.children.isEmpty)
        #expect(card.keyValues.first { $0.id == "next-offset" }?.value == "9")
        #expect(card.body == RuntimeL10n.appleNative("The first remaining match does not fit the output budget. Increase the budget or choose a smaller text range before requesting this page again."))
        #expect(card.footnote?.isEmpty == false)
    }

    @Test func previewLimitsRetainNativeCountAndOrderWithoutClaimingMoreNativeMatches() throws {
        let matches = (0..<55).map { match("link", text: "native-\($0)", location: $0 * 100) }
        let result = try decode(page(matches))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result,
            locale: Locale(identifier: "en_US_POSIX")).first)
        #expect(card.children.count == AppleNativeTool.dataDetectionPreviewLimit)
        #expect(card.children.first?.id == "data-detection-match-0")
        #expect(card.children.last?.id == "data-detection-match-49")
        #expect(card.keyValues.first { $0.id == "returned-matches" }?.value == "55")
        #expect(card.footnote?.contains("50") == true && card.footnote?.contains("55") == true)
        #expect(card.body == RuntimeL10n.appleNative("Native text detection completed for this page."))
        #expect(card.actions.isEmpty)
    }

    @Test func longValuesAndLargeComponentPreviewsKeepExactCopyAndExplicitTruncation() throws {
        let text = String(repeating: "אב", count: 2_048)
        let components = Dictionary(uniqueKeysWithValues: (0..<35).map { ("native-key-\($0)", "value-\($0)") })
        let result = try decode(page([match("address", text: text, extra: ["components": components])]))
        let card = try #require(AppleNativeTool.dataDetectionPresentationBlocks(result).first?.children.first)
        #expect(card.keyValues.first { $0.id == "matched-text" }?.value == String(text.prefix(2_048)) + "…")
        #expect(card.actions.contains { $0.text == text })
        #expect(card.keyValues.filter { $0.id.hasPrefix("component-") }.count == 32)
        #expect(card.footnote?.contains("32") == true && card.footnote?.contains("35") == true)
        #expect(result.matches.first?.components?.count == 35)
        assertCopyOnly([card])
    }

    @Test(arguments: ["missing_input", "negative_offset", "zero_limit", "missing_more", "missing_cursor", "wrong_cursor", "spurious_cursor", "spurious_stop", "outside_range", "wrong_text_length", "unrequested_type", "missing_capability"])
    func incompleteNativeEnvelopeCannotBecomeASuccessCard(_ fault: String) throws {
        var fields = page([match("link", text: "native")])
        switch fault {
        case "missing_input": fields.removeValue(forKey: "inputUTF16Length")
        case "negative_offset": fields["offset"] = -1
        case "zero_limit": fields["limit"] = 0
        case "missing_more": fields.removeValue(forKey: "hasMore")
        case "missing_cursor": fields["hasMore"] = true; fields["stopReason"] = "output_bytes"
        case "wrong_cursor": fields["hasMore"] = true; fields["stopReason"] = "output_bytes"; fields["nextOffset"] = 99
        case "spurious_cursor": fields["nextOffset"] = 1
        case "spurious_stop": fields["stopReason"] = "output_bytes"
        case "outside_range": fields["matches"] = [match("link", text: "native", location: 65_535)]
        case "wrong_text_length": fields["matches"] = [["type": "link", "text": "native", "rangeUTF16": ["location": 0, "length": 1]]]
        case "unrequested_type": fields["checkingTypes"] = ["date"]
        default: fields = ["operation": "capabilities", "matches": []]
        }
        #expect(throws: (any Error).self) { _ = try decode(fields) }
    }

    @Test func wireSizeAndPreCancellationStopBeforePresentation() async throws {
        let oversized = String(repeating: " ", count: HanlinDataDetectionRequest.maximumOutputBytes + 1)
        #expect(throws: (any Error).self) { _ = try AppleNativeTool.dataDetectionDecodedResult(oversized) }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: page([])), as: UTF8.self)
        let task = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return try AppleNativeTool.dataDetectionDecodedResult(json)
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test func untouchedComposerPreservesModelSelectionRangesAndNativeDefaults() throws {
        let composer = AppleNativeTool.dataDetectionComposer
        try composer.validateDefinition()
        let fields = composer.panels.flatMap(\.fields)
        #expect(fields.allSatisfy { $0.kind != .toggle })
        #expect(fields.first { $0.key == "checkingType" }?.defaultValue == .string("model"))
        #expect(fields.filter { $0.key != "checkingType" }.allSatisfy { $0.defaultValue == nil })
        let original: HanlinObject<HanlinJSONValue> = ["text": .string("native text"),
            "types": .array([.string("date"), .string("phone_number")]),
            "rangeUTF16": .object(["location": .integer(0), "length": .integer(11)])]
        for configuration: HanlinObject<HanlinJSONValue> in [[:], ["checkingType": .string("model")]] {
            var parameters = original
            try AppleNativeTool.applyDataDetectionComposer(configuration: configuration,
                operationID: "dataDetection.detect", parameters: &parameters)
            #expect(parameters == original)
        }
    }

    @Test(arguments: ["all", "phone_number", "link"])
    func explicitComposerSelectionAndZeroOffsetUseCanonicalNativeAdmission(_ selection: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["text": .string("native text")]
        try AppleNativeTool.applyDataDetectionComposer(configuration: [
            "checkingType": .string(selection), "offset": .integer(0), "limit": .integer(1),
            "maximumResultBytes": .integer(1_024)
        ], operationID: "dataDetection.detect", parameters: &parameters)
        let expected = selection == "all" ? HanlinDataDetectionType.allCases.map(\.rawValue) : [selection]
        #expect(parameters["types"] == .array(expected.map(HanlinJSONValue.string)))
        #expect(parameters["offset"] == .integer(0) && parameters["limit"] == .integer(1))
        try AppleNativeTool.validateDataDetectionInputs(operationID: "dataDetection.detect", parameters: parameters, inputCount: 0)
        var passive: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyDataDetectionComposer(configuration: ["checkingType": .string(selection), "limit": .integer(1)],
            operationID: "dataDetection.capabilities", parameters: &passive)
        #expect(passive.isEmpty)
    }

    @Test func invalidComposerSettingsDoNotPartiallyChangeTheOriginalRequest() throws {
        let invalid: [HanlinObject<HanlinJSONValue>] = [
            ["checkingType": .string("spelling")], ["limit": .number(1.5)], ["limit": .integer(0)],
            ["offset": .integer(-1)], ["maximumResultBytes": .integer(1_023)], ["path": .string("/tmp/forged")]
        ]
        for setting in invalid {
            var parameters: HanlinObject<HanlinJSONValue> = ["text": .string("native"), "limit": .integer(5)]
            let original = parameters
            #expect(throws: (any Error).self) {
                try AppleNativeTool.applyDataDetectionComposer(configuration: setting,
                    operationID: "dataDetection.detect", parameters: &parameters)
            }
            #expect(parameters == original)
        }
    }

    @Test(arguments: [-1, 1, 2])
    func textOnlyHostAdmissionRejectsEveryNonzeroAttachmentCount(_ count: Int) {
        #expect(throws: (any Error).self) {
            try AppleNativeTool.validateDataDetectionInputs(operationID: "dataDetection.detect",
                parameters: ["text": .string("native")], inputCount: count)
        }
    }

    @Test func originalHostAdmissionRejectsMismatchedOperationsAndRawAuthority() throws {
        let bad: [HanlinObject<HanlinJSONValue>] = [
            ["operation": .string("capabilities"), "text": .string("native")],
            ["text": .string("native"), "url": .string("file:///tmp/input")],
            ["text": .string("native"), "grant": .object([:])]
        ]
        for parameters in bad {
            #expect(throws: (any Error).self) {
                try AppleNativeTool.validateDataDetectionInputs(operationID: "dataDetection.detect",
                    parameters: parameters, inputCount: 0)
            }
        }
    }


    @Test func installedToolUsesOnlyTheOriginalDataDetectionFamily() throws {
        let tool = AppleNativeTool(kind: .dataDetection)
        #expect(tool.name == "apple_data_detection")
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let envelope = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(envelope["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        #expect(ids == ["dataDetection.capabilities", "dataDetection.detect"])
        #expect(Set(properties.keys) == Set(["operationID", "parameters"]))
        let parameters = try #require(properties["parameters"] as? [String: Any])
        let nativeFields = try #require(parameters["properties"] as? [String: Any])
        #expect(nativeFields["text"] != nil && nativeFields["rangeUTF16"] != nil)
        #expect(nativeFields["url"] == nil && nativeFields["inputAttachments"] == nil)
        #expect(tool.catalogEntry.composerConfiguration != nil)
        let metadata = try #require(HanlinHostCapabilityMetadata.allKnown.first { $0.id == "dataDetection" })
        #expect(!metadata.requiresSystemAuthorization)
    }

    @Test(arguments: ["attachment", "unknownField", "mismatchedOperation", "oversizedWire", "otherFamily"])
    func centralToolRejectsInvalidInputBeforeAnyAttachmentRead(_ example: String) async throws {
        let probe = DataDetectionAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en",
            attachmentResolver: { _ in await probe.read() })
        var parameters: HanlinObject<HanlinJSONValue> = ["text": .string("https://example.com/")]
        if example == "unknownField" { parameters["inputPath"] = .string("/tmp/not-issued") }
        if example == "mismatchedOperation" { parameters["operation"] = .string("capabilities") }
        var fields: HanlinObject<HanlinJSONValue> = [
            "operationID": .string(example == "otherFamily" ? "vision.recognize_text" : "dataDetection.detect"),
            "parameters": .object(parameters)
        ]
        if example == "attachment" { fields["inputAttachments"] = .array([.string("not-issued")]) }
        var json = String(decoding: try HanlinJSONValue.object(fields).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        if example == "oversizedWire" {
            json += String(repeating: " ", count: HanlinDataDetectionRequest.maximumRequestBytes + 4_097)
        }
        let result = await AppleNativeTool(kind: .dataDetection).execute(argumentsJSON: json, context: context)
        #expect(result.isError)
        let reads = await probe.reads
        #expect(reads == 0)
    }

    @Test func originalBrokerReturnsTheTypedNativeDateEnvelope() async throws {
        let parameters = #"{"text":"Meeting on December 4, 2026 at 10:30 AM UTC.","types":["date"]}"#
        let request = try HanlinAppleDataDetectionHostRequest.decode(operationID: "dataDetection.detect",
            parametersJSON: parameters, inputCount: 0)
        let native = try await HanlinAppleDataDetectionService().execute(request)
        #expect(!native.matches.isEmpty)
        let wire = try await HanlinHostServicesBroker.shared.systemServices.executeApple(
            operationID: "dataDetection.detect", parametersJSON: parameters, context: .forAgent())
        let result = try AppleNativeTool.dataDetectionDecodedResult(wire)
        #expect(result.operation == .detect && result.matches.count == native.matches.count)
        for (returned, actual) in zip(result.matches, native.matches) {
            #expect(returned.rangeUTF16 == actual.rangeUTF16 && returned.text == actual.text)
            #expect(returned.date == actual.date && returned.timeZoneIdentifier == actual.timeZoneIdentifier)
            #expect(returned.durationSeconds == actual.durationSeconds)
        }
        #expect(result.hasMore == native.hasMore && result.nextOffset == native.nextOffset)
    }

    private func match(_ type: String, text: String, location: Int = 0,
        extra: [String: Any] = [:]) -> [String: Any] {
        var value: [String: Any] = ["type": type, "text": text,
            "rangeUTF16": ["location": location, "length": text.utf16.count]]
        value.merge(extra) { _, latest in latest }
        return value
    }

    private func page(_ matches: [[String: Any]], offset: Int = 0,
        hasMore: Bool = false, stopReason: String? = nil, limit: Int = 100) -> [String: Any] {
        var value: [String: Any] = ["operation": "detect", "matches": matches,
            "inputUTF16Length": 65_536, "searchedRangeUTF16": ["location": 0, "length": 65_536],
            "checkingTypes": HanlinDataDetectionType.allCases.map(\.rawValue),
            "offset": offset, "limit": limit, "maximumResultBytes": 262_144, "hasMore": hasMore]
        if hasMore { value["nextOffset"] = offset + matches.count }
        if let stopReason { value["stopReason"] = stopReason }
        return value
    }

    private func decode(_ fields: [String: Any]) throws -> HanlinDataDetectionResult {
        let data = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
        return try AppleNativeTool.dataDetectionDecodedResult(String(decoding: data, as: UTF8.self))
    }

    private func assertCopyOnly(_ blocks: [NativeUIBlock]) {
        for block in blocks {
            #expect(block.url == nil && block.imageURL == nil && block.file == nil && block.embeddedImageBase64 == nil)
            #expect(block.actions.allSatisfy { $0.type == .copyText && $0.url == nil && $0.route == nil && $0.nativeAction == nil && $0.file == nil })
            #expect(block.items.allSatisfy { $0.url == nil && $0.imageURL == nil })
            assertCopyOnly(block.children)
        }
    }
}
