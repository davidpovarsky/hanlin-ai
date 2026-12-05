import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS)
import MapKit
#endif

@Suite("Original Maps request input admission")
struct HanlinAppleMapInputAdmissionTests {
    private static func budget(wire: Int = 4_096, string: Int = 64,
                               total: Int = 512, elements: Int = 16) -> HanlinAppleMapInputBudget {
        .init(maximumRequestJSONBytes: wire, maximumStringUTF8Bytes: string,
              maximumTotalStringUTF8Bytes: total, maximumCollectionElements: elements)
    }

    private static func invalidReason(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            return reason
        } catch {
            return "unexpected_error: \(error)"
        }
    }

    @Test
    func standardPolicyIsTrustedSwiftOnlyWorkAdmission() throws {
        let policy = HanlinAppleMapInputBudget.standard
        #expect(policy.maximumRequestJSONBytes == 64 * 1_048_576)
        #expect(policy.maximumStringUTF8Bytes == 1_048_576)
        #expect(policy.maximumTotalStringUTF8Bytes == 8 * 1_048_576)
        #expect(policy.maximumCollectionElements == 65_536)
        let erased: Any = policy
        #expect(!(erased is any Encodable) && !(erased is any Decodable))
        try policy.validateWireByteCount(0)
    }

    @Test(arguments: Array(0..<8))
    func invalidPoliciesRejectBeforeMalformedWireOrTypedEncoding(choice: Int) {
        let value = choice.isMultiple(of: 2) ? 0 : -1
        let policy: HanlinAppleMapInputBudget
        switch choice / 2 {
        case 0: policy = Self.budget(wire: value)
        case 1: policy = Self.budget(string: value)
        case 2: policy = Self.budget(total: value)
        default: policy = Self.budget(elements: value)
        }
        let raw = Self.invalidReason {
            _ = try HanlinMapOperationRequest.decode("{", inputBudget: policy)
        }
        let request = HanlinMapOperationRequest(operation: .nearby,
            coordinate: .init(latitude: .nan, longitude: 0), radiusMeters: 1)
        let typed = Self.invalidReason { try request.validate(inputBudget: policy) }
        #expect(raw == "invalid_map_input_budget")
        #expect(typed == "invalid_map_input_budget")
    }

    @Test(arguments: ["Cafe", "שלום", "🗺️"])
    func rawBoundaryCountsUTF8BeforeData(text: String) throws {
        let json = "{\"operation\":\"search\",\"query\":\"\(text)\"}"
        let count = json.utf8.count
        let exact = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget(wire: count))
        #expect(exact.query == text)
        let reason = Self.invalidReason {
            _ = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget(wire: count - 1))
        }
        #expect(reason == "map_request_json_byte_limit")
    }

    @Test
    func overWireBudgetRejectsBeforeOriginalMalformedParser() {
        let reason = Self.invalidReason {
            _ = try HanlinMapOperationRequest.decode("{{", inputBudget: Self.budget(wire: 1))
        }
        #expect(reason == "map_request_json_byte_limit")
        let within = Self.invalidReason {
            _ = try HanlinMapOperationRequest.decode("{", inputBudget: Self.budget(wire: 1))
        }
        #expect(within?.hasPrefix("unexpected_error:") == true,
            "A within-budget malformed object must still use the original Foundation parser.")
    }

    @Test(arguments: [-1, 5])
    func explicitWireCountRejectsNegativeAndOneOverBoundary(count: Int) throws {
        let policy = Self.budget(wire: 4)
        try policy.validateWireByteCount(4)
        let reason = Self.invalidReason { try policy.validateWireByteCount(count) }
        #expect(reason == "map_request_json_byte_limit")
    }

    @Test(arguments: ["query", "regionPriority", "transport", "name"])
    func everyScalarTextSiteGetsItsUTF8Boundary(field: String) throws {
        var request = HanlinMapOperationRequest(operation: .search, query: "x")
        let text: String
        switch field {
        case "query":
            text = "שלום"; request.query = text
        case "regionPriority":
            text = "required"; request.regionPriority = text
            request.region = .init(center: .init(latitude: 0, longitude: 0),
                                   latitudeDelta: 1, longitudeDelta: 1)
        case "transport":
            text = "walking"
            request = .init(operation: .eta, source: .init(latitude: 0, longitude: 0),
                            destination: .init(latitude: 1, longitude: 1), transport: text)
        default:
            text = "שלום"
            request = .init(operation: .mapURL, coordinate: .init(latitude: 0, longitude: 0), name: text)
        }
        let count = text.utf8.count
        try request.validate(inputBudget: Self.budget(string: count))
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(string: count - 1))
        }
        #expect(reason == "map_string_utf8_byte_limit")
    }

    @Test(arguments: ["categories", "excludedCategories", "resultTypes"])
    func everyCollectionTextSiteGetsItsUTF8Boundary(field: String) throws {
        var request = HanlinMapOperationRequest(operation: .search, query: "x")
        let text: String
        switch field {
        case "categories": text = "cafe"; request.categories = [text]
        case "excludedCategories": text = "bank"; request.excludedCategories = [text]
        default: text = "pointOfInterest"; request.resultTypes = [text]
        }
        try request.validate(inputBudget: Self.budget(string: text.utf8.count))
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(string: text.utf8.count - 1))
        }
        #expect(reason == "map_string_utf8_byte_limit")
    }

    @Test(arguments: ["categories", "excludedCategories", "resultTypes"])
    func collectionCountsPrecedeStringWalkAndEncoder(field: String) {
        let large = String(repeating: "x", count: 1_024)
        var request = HanlinMapOperationRequest(operation: .search, query: large, radiusMeters: .nan)
        switch field {
        case "categories": request.categories = [large, large]
        case "excludedCategories": request.excludedCategories = [large, large]
        default: request.resultTypes = [large, large]
        }
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(string: 1, elements: 1))
        }
        #expect(reason == "map_collection_element_limit",
            "Count admission precedes both oversized text and a non-finite value that JSONEncoder would reject.")
    }

    @Test
    func aggregateCollectionCountPrecedesConflictingFilterSemantics() {
        let request = HanlinMapOperationRequest(operation: .search, query: "x",
            categories: ["cafe"], excludedCategories: ["bank"], resultTypes: ["address"])
        let over = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(elements: 2))
        }
        let admitted = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(elements: 3))
        }
        #expect(over == "map_collection_element_limit")
        #expect(admitted == "conflicting_map_category_filters")
    }

    @Test
    func repeatedStringsConsumeSharedBudgetForEveryOccurrence() throws {
        let request = HanlinMapOperationRequest(operation: .search, query: "cafe",
                                               categories: ["cafe", "cafe"])
        try request.validate(inputBudget: Self.budget(string: 4, total: 12, elements: 2))
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(string: 4, total: 11, elements: 2))
        }
        #expect(reason == "map_total_string_utf8_byte_limit")
        #expect(request.categories == ["cafe", "cafe"])
    }

    @Test
    func scalarAndCollectionValuesShareOneByteLedger() throws {
        let request = HanlinMapOperationRequest(operation: .search, query: "x",
            categories: ["cafe"], resultTypes: ["address"], regionPriority: "default")
        let total = 1 + 4 + 7 + 7
        try request.validate(inputBudget: Self.budget(string: 7, total: total, elements: 2))
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(string: 7, total: total - 1, elements: 2))
        }
        #expect(reason == "map_total_string_utf8_byte_limit")
    }

    @Test
    func nilEmptyCollectionsAndExplicitFalseKeepTheirOriginalMeaning() throws {
        let values: [[String]?] = [nil, []]
        for categories in values {
            let request = HanlinMapOperationRequest(operation: .search, query: "x", categories: categories)
            let bytes = try JSONEncoder().encode(request)
            let json = try #require(String(data: bytes, encoding: .utf8))
            let decoded = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget(elements: 1))
            #expect(decoded.categories == categories)
            #expect(decoded.excludedCategories == nil && decoded.resultTypes == nil)
        }
        let request = HanlinMapOperationRequest(operation: .directions,
            source: .init(latitude: 0, longitude: 0), destination: .init(latitude: 1, longitude: 1),
            alternateRoutes: false, avoidTolls: false, avoidHighways: false, includeGeometry: false)
        let bytes = try JSONEncoder().encode(request)
        let json = try #require(String(data: bytes, encoding: .utf8))
        let decoded = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget(elements: 1))
        #expect(decoded.alternateRoutes == false && decoded.avoidTolls == false)
        #expect(decoded.avoidHighways == false && decoded.includeGeometry == false)
    }

    @Test
    func duplicateResultTypesDoNotAcquireAnInventedThreeElementLimit() throws {
        let values = Array(repeating: "address", count: 5)
        let request = HanlinMapOperationRequest(operation: .search, query: "x", resultTypes: values)
        try request.validate(inputBudget: Self.budget(elements: 5))
        let bytes = try JSONEncoder().encode(request)
        let json = try #require(String(data: bytes, encoding: .utf8))
        let decoded = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget(elements: 5))
        #expect(decoded.resultTypes == values)
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(elements: 4))
        }
        #expect(reason == "map_collection_element_limit")
    }

    @Test
    func typedEncodedByteBoundaryUsesOriginalEncoderBytes() throws {
        let request = HanlinMapOperationRequest(operation: .search, query: "\u{0001}/\\\"")
        let originalBytes = try JSONEncoder().encode(request)
        try request.validate(inputBudget: Self.budget(wire: originalBytes.count))
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(wire: originalBytes.count - 1))
        }
        #expect(reason == "map_request_json_byte_limit")
        #expect(originalBytes.count > (request.query?.utf8.count ?? 0))
    }

    @Test
    func relaxedTrustedPolicySurvivesDecodeAndValidation() throws {
        let count = HanlinAppleMapInputBudget.standard.maximumStringUTF8Bytes + 1
        let query = String(repeating: "q", count: count)
        let json = "{\"operation\":\"search\",\"query\":\"\(query)\"}"
        let policy = HanlinAppleMapInputBudget(maximumStringUTF8Bytes: count,
                                              maximumTotalStringUTF8Bytes: count)
        let request = try HanlinMapOperationRequest.decode(json, inputBudget: policy)
        try request.validate(inputBudget: policy)
        #expect(request.query == query)
        let defaultReason = Self.invalidReason { try request.validate() }
        #expect(defaultReason == "map_string_utf8_byte_limit")
    }

    @Test
    func originalFunctionReferencesAndSixIdentifiersRemainAvailable() throws {
        let decode: (String) throws -> HanlinMapOperationRequest = HanlinMapOperationRequest.decode
        let validate: (HanlinMapOperationRequest) -> () throws -> Void = HanlinMapOperationRequest.validate
        let request = try decode(#"{"operation":"categories"}"#)
        try validate(request)()
        #expect(HanlinMapOperation.allCases.map(\.rawValue) ==
                ["search", "nearby", "directions", "eta", "categories", "map_url"])
    }

    @Test(arguments: ["inputBudget", "maximumRequestJSONBytes", "maximumCollectionElements"])
    func JSONCannotSupplyTrustedWorkPolicy(key: String) {
        let json = "{\"operation\":\"search\",\"query\":\"x\",\"\(key)\":1}"
        let reason = Self.invalidReason {
            _ = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget())
        }
        #expect(reason == "unknown_or_nonobject_apple_request")
    }

    @Test
    func originalExplicitNullOptionalCollectionsRemainAccepted() throws {
        let json = #"{"operation":"search","query":"x","categories":null,"excludedCategories":null,"resultTypes":null}"#
        let request = try HanlinMapOperationRequest.decode(json, inputBudget: Self.budget(elements: 1))
        #expect(request.query == "x")
        #expect(request.categories == nil && request.excludedCategories == nil && request.resultTypes == nil)
    }

    @Test
    func workAdmissionDoesNotInventRadiusDateOrRegionQuotas() throws {
        let requests: [HanlinMapOperationRequest] = [
            .init(operation: .nearby, coordinate: .init(latitude: 0, longitude: 0),
                  radiusMeters: 1_000_000_000_000),
            .init(operation: .nearby,
                  region: .init(center: .init(latitude: 0, longitude: 0),
                                latitudeDelta: 180, longitudeDelta: 360)),
            .init(operation: .eta, source: .init(latitude: 0, longitude: 0),
                  destination: .init(latitude: 1, longitude: 1), arrivalDate: .distantFuture)
        ]
        for request in requests {
            try request.validate(inputBudget: Self.budget(string: 1, total: 1, elements: 1))
        }
        // This is contract admission only. Original MapKit radius limits and
        // actual supported route/date behavior still apply at native execution.
    }

    @Test
    func subtractionLedgersRejectOverflowWithoutAllocatingHugeCollections() throws {
        let policy = HanlinAppleMapInputBudget(maximumRequestJSONBytes: .max,
            maximumStringUTF8Bytes: .max, maximumTotalStringUTF8Bytes: .max,
            maximumCollectionElements: .max)
        var admission = try HanlinAppleMapInputAdmission(budget: policy)
        try admission.chargeCollection(.max)
        try admission.chargeStringByteCount(.max)
        #expect(admission.remainingCollectionElements == 0 && admission.remainingStringUTF8Bytes == 0)
        let countReason = Self.invalidReason { try admission.chargeCollection(1) }
        let textReason = Self.invalidReason { try admission.chargeStringByteCount(1) }
        let negativeReason = Self.invalidReason { try admission.chargeStringByteCount(-1) }
        #expect(countReason == "map_collection_element_limit")
        #expect(textReason == "map_total_string_utf8_byte_limit")
        #expect(negativeReason == "map_string_utf8_byte_limit")
    }

    #if os(iOS)
    /// Compile the original and explicit-budget public native entrypoints without
    /// executing a MapKit query or opening a UI. This is not a runtime test.
    @MainActor
    private static func nativePublicFunctionReferences(_ service: HanlinAppleMapsService) {
        let execute: @MainActor (HanlinMapOperationRequest) async throws -> HanlinMapOperationResult = service.execute
        let executeWithBudget: @MainActor (HanlinMapOperationRequest, HanlinAppleMapInputBudget) async throws
            -> HanlinMapOperationResult = service.execute
        let search: @MainActor (HanlinMapOperationRequest) async throws -> [MKMapItem] = service.searchNative
        let searchWithBudget: @MainActor (HanlinMapOperationRequest, HanlinAppleMapInputBudget) async throws
            -> [MKMapItem] = service.searchNative
        let url: @MainActor (HanlinMapOperationRequest) throws -> URL = HanlinAppleMapsService.mapsURL
        let urlWithBudget: @MainActor (HanlinMapOperationRequest, HanlinAppleMapInputBudget) throws
            -> URL = HanlinAppleMapsService.mapsURL
        _ = (execute, executeWithBudget, search, searchWithBudget, url, urlWithBudget)
    }
    #endif
}
