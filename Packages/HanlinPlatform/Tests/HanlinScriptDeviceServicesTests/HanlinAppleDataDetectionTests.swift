import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Foundation data detection")
struct HanlinAppleDataDetectionTests {
    private func request(_ text: String, types: [HanlinDataDetectionType] = [.link]) -> HanlinDataDetectionRequest {
        var value = HanlinDataDetectionRequest(operation: .detect)
        value.text = text; value.types = types
        return value
    }

    private func checkingType(_ type: HanlinDataDetectionType) -> NSTextCheckingResult.CheckingType {
        switch type {
        case .date: .date
        case .address: .address
        case .link: .link
        case .phoneNumber: .phoneNumber
        case .transitInformation: .transitInformation
        }
    }

    @Test func capabilitiesArePassiveAndDescribeOnlyPublicDetectorTypes() async throws {
        let result = try await HanlinAppleDataDetectionService().execute(.init(operation: .capabilities))
        let capability = try #require(result.capabilities)
        #expect(capability.checkingTypes == HanlinDataDetectionType.allCases)
        #expect(capability.rangeEncoding == "utf16")
        #expect(!capability.supportsLocaleOverride && !capability.supportsReferenceDateOverride && !capability.opensDetectedValues)
        #expect(capability.maximumTextUTF16Count == 65_536 && capability.maximumTextUTF8Count == 131_072)
        #expect(result.matches.isEmpty && result.hasMore == nil && result.searchedRangeUTF16 == nil)
    }

    @Test(arguments: [
        (HanlinDataDetectionType.link, "שלום 👋🏽 e\u{0301} https://example.com/a?q=1 סוף"),
        (.phoneNumber, "שלום 🙂 Call +1 (415) 555-0123 then continue."),
        (.date, "Meeting on December 4, 2026 at 10:30 AM UTC."),
        (.address, "Meet at 1 Infinite Loop, Cupertino, CA 95014."),
        (.transitInformation, "Flight AA100 departs soon.")
    ])
    func nativeTypedMatchesPreserveOriginalTextRangesAndOptionalValues(_ kind: HanlinDataDetectionType,
                                                                      _ text: String) async throws {
        let value = request(text, types: [kind])
        let actual = try await HanlinAppleDataDetectionService().execute(value)
        let detector = try NSDataDetector(types: checkingType(kind).rawValue)
        let native = detector.matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
        #expect(!native.isEmpty)
        #expect(actual.matches.count == native.count && actual.hasMore == false)
        #expect(actual.inputUTF16Length == text.utf16.count && value.text == text)
        for (mapped, original) in zip(actual.matches, native) {
            #expect(mapped.type == kind && original.resultType == checkingType(kind))
            #expect(mapped.rangeUTF16.location == original.range.location && mapped.rangeUTF16.length == original.range.length)
            #expect(mapped.text == (text as NSString).substring(with: original.range))
            #expect(mapped.url == original.url && mapped.date == original.date)
            #expect(mapped.timeZoneIdentifier == original.timeZone?.identifier)
            #expect(mapped.durationSeconds == (kind == .date ? original.duration : nil))
            #expect(mapped.phoneNumber == original.phoneNumber)
            let components = original.components.map { Dictionary(uniqueKeysWithValues: $0.map { ($0.key.rawValue, $0.value) }) }
            #expect(mapped.components == components)
        }
        let bytes = try HanlinAppleJSONValueTransport.encodedDTOData(actual)
        let roundTrip = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinDataDetectionResult.self, from: bytes)
        #expect(roundTrip.matches.count == actual.matches.count)
        for (encoded, original) in zip(roundTrip.matches, actual.matches) {
            #expect(encoded.rangeUTF16 == original.rangeUTF16 && encoded.text == original.text)
            #expect(encoded.url == original.url && encoded.components == original.components)
            if let date = original.date {
                let restored = try #require(encoded.date)
                #expect(abs(restored.timeIntervalSince1970 - date.timeIntervalSince1970) < 0.000_001)
            } else { #expect(encoded.date == nil) }
            #expect(encoded.timeZoneIdentifier == original.timeZoneIdentifier && encoded.durationSeconds == original.durationSeconds)
        }
        print("DATA_DETECTION_NATIVE type=\(kind.rawValue) matches=\(native.count) inputUTF16=\(text.utf16.count) resultBytes=\(bytes.count)")
    }

    @Test(arguments: [1, 2, 20])
    func pagingUsesNativeMatchOrderAndActualLookahead(_ pageSize: Int) async throws {
        let text = (0..<7).map { "https://example.com/item/\($0)" }.joined(separator: " שלום 🙂 ")
        let native = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            .matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
        #expect(native.count == 7)
        var value = request(text); value.limit = pageSize
        var offsets: [Int] = [], collected: [HanlinDataDetectionMatch] = []
        repeat {
            let result = try await HanlinAppleDataDetectionService().execute(value)
            offsets.append(try #require(result.offset))
            collected += result.matches
            #expect(result.matches.count <= pageSize)
            if result.hasMore == true {
                #expect(result.stopReason == .matchLimit)
                let next = try #require(result.nextOffset)
                #expect(next == value.effectiveOffset + result.matches.count && next > value.effectiveOffset)
                value.offset = next
            } else {
                #expect(result.nextOffset == nil && result.stopReason == nil)
                break
            }
        } while offsets.count < 8
        #expect(collected.map(\.rangeUTF16.location) == native.map(\.range.location))
        #expect(collected.map(\.url) == native.map(\.url))
        value.offset = Int.max
        let beyond = try await HanlinAppleDataDetectionService().execute(value)
        #expect(beyond.matches.isEmpty && beyond.hasMore == false && beyond.nextOffset == nil)
    }

    @Test func selectedSubrangeKeepsAbsoluteUTF16OffsetsInMixedText() async throws {
        let text = "א🙂e\u{0301} https://example.com/one שלום https://example.org/two סוף"
        let selected = (text as NSString).range(of: "https://example.org/two")
        var value = request(text)
        value.rangeUTF16 = .init(location: selected.location, length: selected.length)
        let actual = try await HanlinAppleDataDetectionService().execute(value)
        let native = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            .matches(in: text, range: selected)
        #expect(native.count == 1 && actual.matches.count == 1)
        #expect(actual.searchedRangeUTF16 == value.rangeUTF16)
        #expect(actual.matches.first?.rangeUTF16.location == selected.location)
        #expect(actual.matches.first?.text == (text as NSString).substring(with: selected))
        #expect(actual.matches.first?.url == native.first?.url)
    }

    @Test(arguments: [(-1, 0), (0, -1), (2, 0), (1, 1), (0, Int.max), (Int.max, 0), (100, 1)])
    func invalidUTF16BoundariesUseTheOriginalRangeAdmission(_ location: Int, _ length: Int) throws {
        var value = request("א🙂e\u{0301} https://example.com/")
        value.rangeUTF16 = .init(location: location, length: length)
        #expect(throws: (any Error).self) { try value.validate() }
        let json = String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        #expect(throws: (any Error).self) { _ = try HanlinDataDetectionRequest.decode(json) }
    }

    @Test(arguments: [
        #"{"operation":"unknown"}"#,
        #"{"operation":"detect"}"#,
        #"{"operation":"detect","text":null}"#,
        #"{"operation":"detect","text":42}"#,
        #"{"operation":"detect","text":"text","types":[]}"#,
        #"{"operation":"detect","text":"text","types":["link","link"]}"#,
        #"{"operation":"detect","text":"text","types":["spelling"]}"#,
        #"{"operation":"detect","text":"text","types":null}"#,
        #"{"operation":"detect","text":"text","rangeUTF16":{"location":0,"length":1,"unit":"bytes"}}"#,
        #"{"operation":"detect","text":"text","rangeUTF16":{"location":0,"length":null}}"#,
        #"{"operation":"detect","text":"text","rangeUTF16":true}"#,
        #"{"operation":"detect","text":"text","offset":-1}"#,
        #"{"operation":"detect","text":"text","limit":0}"#,
        #"{"operation":"detect","text":"text","limit":1001}"#,
        #"{"operation":"detect","text":"text","limit":1.5}"#,
        #"{"operation":"detect","text":"text","maximumResultBytes":1023}"#,
        #"{"operation":"detect","text":"text","maximumResultBytes":1048577}"#,
        #"{"operation":"detect","text":"text","url":"file:///not-issued"}"#,
        #"{"operation":"detect","text":"text","grant":"not-issued"}"#,
        #"{"operation":"detect","text":"text","locale":"he-IL"}"#,
        #"{"operation":"detect","text":"text","referenceDate":"2026-12-04"}"#,
        #"{"operation":"capabilities","text":"text"}"#,
        #"[]"#,
        #"null"#
    ])
    func unknownNullAndIrrelevantFieldsFailBeforeNativeWork(_ json: String) {
        #expect(throws: (any Error).self) { _ = try HanlinDataDetectionRequest.decode(json) }
    }

    @Test func textAndWireBoundsUseActualUnicodeUnits() throws {
        let exact = String(repeating: "é", count: HanlinDataDetectionRequest.maximumTextUTF16Count)
        #expect(exact.utf16.count == 65_536 && exact.utf8.count == 131_072)
        try request(exact).validate()
        #expect(throws: (any Error).self) { try request(exact + "a").validate() }
        let utf8Overflow = String(repeating: "界", count: 50_000)
        #expect(utf8Overflow.utf16.count < 65_536 && utf8Overflow.utf8.count > 131_072)
        #expect(throws: (any Error).self) { try request(utf8Overflow).validate() }
        let prefix = #"{"operation":"capabilities"}"#
        let atWireLimit = prefix + String(repeating: " ", count: HanlinDataDetectionRequest.maximumRequestBytes - prefix.utf8.count)
        let accepted = try HanlinDataDetectionRequest.decode(atWireLimit)
        #expect(accepted.operation == .capabilities)
        #expect(throws: (any Error).self) { _ = try HanlinDataDetectionRequest.decode(atWireLimit + " ") }
    }

    @Test func outputBudgetStopsWithoutInventingACompleteOrTotalResult() async throws {
        let text = (0..<20).map { "https://example.com/native-item/\($0)" }.joined(separator: " שלום ")
        let native = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            .matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
        #expect(native.count == 20)
        var value = request(text); value.maximumResultBytes = 1_024
        let stopped = try await HanlinAppleDataDetectionService().execute(value)
        let stoppedBytes = try HanlinAppleJSONValueTransport.encodedDTOData(stopped)
        #expect(!stopped.matches.isEmpty && stopped.matches.count < native.count && stopped.hasMore == true)
        #expect(stopped.nextOffset == stopped.matches.count)
        #expect(stopped.stopReason == .outputBytes && stoppedBytes.count <= 1_024)
        let fields = try #require(JSONSerialization.jsonObject(with: stoppedBytes) as? [String: Any])
        #expect(fields["totalCount"] == nil && fields["totalMatches"] == nil)
        var collected = stopped.matches
        var next = stopped.nextOffset
        var pages = 1
        while let offset = next, pages < 21 {
            value.offset = offset
            let page = try await HanlinAppleDataDetectionService().execute(value)
            let bytes = try HanlinAppleJSONValueTransport.encodedDTOData(page)
            #expect(bytes.count <= 1_024 && !page.matches.isEmpty)
            collected += page.matches
            next = page.nextOffset
            if page.hasMore == true {
                #expect(page.stopReason == .outputBytes && next == collected.count)
            } else { #expect(next == nil && page.stopReason == nil) }
            pages += 1
        }
        #expect(collected.map(\.rangeUTF16.location) == native.map(\.range.location))
        #expect(collected.map(\.url) == native.map(\.url))
        value.offset = 0
        value.maximumResultBytes = 32_768
        let complete = try await HanlinAppleDataDetectionService().execute(value)
        #expect(complete.matches.count == native.count && complete.hasMore == false)
        #expect(complete.matches.map(\.url) == native.map(\.url))
        print("DATA_DETECTION_BUDGET native=\(native.count) firstPage=\(stopped.matches.count) firstBytes=\(stoppedBytes.count) pages=\(pages)")
    }

    @Test func longLinkInputRetainsApplesActualShorterMatchWithoutInventingCoverage() async throws {
        // The first native gate showed that NSDataDetector does not recognize
        // the whole1800-character path. Preserve that actual API behavior.
        let text = "https://example.com/" + String(repeating: "x", count: 1_800) + " https://example.org/second"
        let actual = try await HanlinAppleDataDetectionService().execute(request(text))
        let native = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            .matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
        #expect(native.count == 2 && actual.matches.count == native.count)
        for (mapped, original) in zip(actual.matches, native) {
            #expect(mapped.rangeUTF16.location == original.range.location && mapped.rangeUTF16.length == original.range.length)
            #expect(mapped.text == (text as NSString).substring(with: original.range) && mapped.url == original.url)
        }
        #expect(actual.inputUTF16Length == text.utf16.count && actual.hasMore == false)
        print("DATA_DETECTION_LONG_LINK inputUTF16=\(text.utf16.count) nativeLengths=\(native.map(\.range.length))")
    }

    @Test(arguments: ["", "...", "שלום עולם hello world"])
    func emptyNativeFindingsRemainValidEmptyResults(_ text: String) async throws {
        let actual = try await HanlinAppleDataDetectionService().execute(request(text))
        let native = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            .matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
        #expect(native.isEmpty && actual.matches.isEmpty && actual.hasMore == false)
        #expect(actual.nextOffset == nil && actual.stopReason == nil)
    }

    @Test func preCancelledCallCannotStartNativeDetection() async {
        let value = request("https://example.com/")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleDataDetectionService().execute(value)
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test func concurrentCallsKeepIndependentOriginalStringsAndRanges() async throws {
        let first = request("א🙂 https://example.com/first")
        let second = request("e\u{0301} שלום https://example.org/second")
        async let left = HanlinAppleDataDetectionService().execute(first)
        async let right = HanlinAppleDataDetectionService().execute(second)
        let pair = try await (left, right)
        let leftRange = (first.text! as NSString).range(of: "https://example.com/first")
        let rightRange = (second.text! as NSString).range(of: "https://example.org/second")
        #expect(pair.0.matches.first?.rangeUTF16.location == leftRange.location)
        #expect(pair.1.matches.first?.rangeUTF16.location == rightRange.location)
        #expect(pair.0.matches.first?.url?.absoluteString == "https://example.com/first")
        #expect(pair.1.matches.first?.url?.absoluteString == "https://example.org/second")
    }

    @Test(arguments: [("dataDetection.capabilities", "{}", HanlinDataDetectionOperation.capabilities),
        ("dataDetection.detect", #"{"text":"שלום 🙂 https://example.com/","types":["link"]}"#, .detect)])
    func hostAdmissionUsesTheOriginalTypedRequest(_ operationID: String, _ parameters: String,
                                                 _ operation: HanlinDataDetectionOperation) throws {
        let value = try HanlinAppleDataDetectionHostRequest.decode(operationID: operationID,
            parametersJSON: parameters, inputCount: 0)
        #expect(value.operation == operation)
        if operation == .detect {
            #expect(value.effectiveOffset == 0 && value.effectiveLimit == 100)
            #expect(value.effectiveMaximumResultBytes == 262_144)
        }
    }

    @Test(arguments: [
        ("dataDetection.detect", #"{"text":"x"}"#, 1),
        ("dataDetection.detect", #"{"text":"x"}"#, -1),
        ("dataDetection.detect", #"{"text":"x"}"#, Int.max),
        ("prefix.dataDetection.detect", #"{"text":"x"}"#, 0),
        ("dataDetection.unknown", "{}", 0),
        ("dataDetection.detect", #"{"operation":"capabilities","text":"x"}"#, 0),
        ("dataDetection.detect", #"{"text":"x","inputPath":"not-issued"}"#, 0),
        ("dataDetection.capabilities", "[]", 0)
    ])
    func hostRejectsUnrequestedResourcesAndConflictingAuthority(_ operationID: String,
                                                              _ parameters: String, _ count: Int) {
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleDataDetectionHostRequest.decode(operationID: operationID,
                parametersJSON: parameters, inputCount: count)
        }
    }

    @Test func familyCatalogAdvertisesExactOperationsAndOptionalNativeMetadata() throws {
        let entries = HanlinAppleCapabilityCatalog.dataDetectionOperations
        #expect(entries.map(\.operationID) == ["dataDetection.capabilities", "dataDetection.detect"])
        for entry in entries {
            let encoded = try HanlinAppleJSONValueTransport.encodedDTOData(entry)
            let fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
            #expect(fields["family"] as? String == "dataDetection")
        }
        var capabilities = HanlinDataDetectionRequest(operation: .capabilities)
        capabilities.limit = 1
        #expect(throws: (any Error).self) { try capabilities.validate() }
        let defaults = try HanlinDataDetectionRequest.decode(#"{"operation":"detect","text":""}"#)
        #expect(defaults.effectiveTypes == HanlinDataDetectionType.allCases)
    }

    @Test func selectedFamilyUsesTheOriginalTypeScriptGenerator() throws {
        let entries = HanlinAppleCapabilityCatalog.dataDetectionOperations
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
        #expect(entries.count == 2)
        #expect(declarations.contains("\"dataDetection.capabilities\"") && declarations.contains("\"dataDetection.detect\""))
        #expect(declarations.contains("\"date\"?: string") && declarations.contains("\"url\"?: string"))
        #expect(declarations.contains("\"timeZoneIdentifier\"?: string") && declarations.contains("\"durationSeconds\"?: number"))
        #expect(declarations.contains("\"components\"?: Record<string, string>"))
        #expect(!declarations.contains("\"speechSynthesis.synthesize\"") && !declarations.contains("\"vision.track_object\""))
        // Pure original-catalog generation: no detector or filesystem output.
        // The qualified gate retains these exact bytes for installed tsc checks.
        print("DATA_DETECTION_TYPES_BASE64=" + Data(declarations.utf8).base64EncodedString())
        let metadata = try HanlinAppleJSONValueTransport.encodedDTOData(entries)
        print("DATA_DETECTION_SCHEMAS_BASE64=" + metadata.base64EncodedString())
    }
}
