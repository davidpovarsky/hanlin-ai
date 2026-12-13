import Foundation

/// Trusted work admission for the original MapKit request. This immutable Swift
/// policy is not Codable and is never accepted from operation JSON. It bounds
/// request processing, not native results, routes, radius, dates, or map regions.
public struct HanlinAppleMapInputBudget: Sendable {
    public let maximumRequestJSONBytes: Int
    public let maximumStringUTF8Bytes: Int
    public let maximumTotalStringUTF8Bytes: Int
    public let maximumCollectionElements: Int

    public static let standard = Self()

    public init(maximumRequestJSONBytes: Int = 64 * 1_048_576,
                maximumStringUTF8Bytes: Int = 1_048_576,
                maximumTotalStringUTF8Bytes: Int = 8 * 1_048_576,
                maximumCollectionElements: Int = 65_536) {
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
        self.maximumCollectionElements = maximumCollectionElements
    }

    /// Check a known Maps request before creating Data or invoking its decoder.
    /// The caller's generic Host/Tool envelope remains a separate boundary.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_request_json_byte_limit")
        }
    }

    func validate() throws {
        guard maximumRequestJSONBytes > 0, maximumStringUTF8Bytes > 0,
              maximumTotalStringUTF8Bytes > 0, maximumCollectionElements > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_map_input_budget")
        }
    }

    func validateRequestValues(_ request: HanlinMapOperationRequest) throws {
        var admission = try HanlinAppleMapInputAdmission(budget: self)
        // Count every collection before encoding, Set, or an element walk.
        // Duplicates are valid original input and consume work per occurrence.
        try admission.chargeCollection(request.categories?.count ?? 0)
        try admission.chargeCollection(request.excludedCategories?.count ?? 0)
        try admission.chargeCollection(request.resultTypes?.count ?? 0)
        for value in [request.query, request.regionPriority, request.transport, request.name] {
            try admission.chargeString(value)
        }
        if let categories = request.categories {
            for value in categories { try admission.chargeString(value) }
        }
        if let categories = request.excludedCategories {
            for value in categories { try admission.chargeString(value) }
        }
        if let types = request.resultTypes {
            for value in types { try admission.chargeString(value) }
        }
    }
}

/// Per-request accounting avoids overflowing accumulated counts. It does not
/// flatten, deduplicate, or otherwise change the caller's original collections.
struct HanlinAppleMapInputAdmission {
    let budget: HanlinAppleMapInputBudget
    private(set) var remainingStringUTF8Bytes: Int
    private(set) var remainingCollectionElements: Int

    init(budget: HanlinAppleMapInputBudget) throws {
        try budget.validate()
        self.budget = budget
        remainingStringUTF8Bytes = budget.maximumTotalStringUTF8Bytes
        remainingCollectionElements = budget.maximumCollectionElements
    }

    mutating func chargeCollection(_ count: Int) throws {
        guard count >= 0, count <= remainingCollectionElements else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_collection_element_limit")
        }
        remainingCollectionElements -= count
    }

    mutating func chargeString(_ value: String?) throws {
        guard let value else { return }
        try chargeStringByteCount(value.utf8.count)
    }

    mutating func chargeStringByteCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumStringUTF8Bytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_string_utf8_byte_limit")
        }
        guard count <= remainingStringUTF8Bytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("map_total_string_utf8_byte_limit")
        }
        remainingStringUTF8Bytes -= count
    }
}
