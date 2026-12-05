import Foundation

/// Trusted admission for caller-supplied MusicKit request work. This policy is
/// deliberately not Codable and is never accepted from operation JSON.
/// It does not limit a native library, response, player queue, or page size.
public struct HanlinAppleMusicInputBudget: Sendable {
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

    /// Call before creating Data or parsing a known Music request. The outer
    /// generic Tool/Host envelope is a separate boundary owned by its caller.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinMusicRequest.invalid("request_json_byte_limit")
        }
    }

    func validate() throws {
        guard maximumRequestJSONBytes > 0, maximumStringUTF8Bytes > 0,
              maximumTotalStringUTF8Bytes > 0, maximumCollectionElements > 0 else {
            throw HanlinMusicRequest.invalid("invalid_input_budget")
        }
    }

    func validateReferenceValue(_ reference: HanlinMusicItemReference) throws {
        var admission = try HanlinAppleMusicInputAdmission(budget: self)
        try admission.chargeCollection(1)
        try admission.chargeString(reference.identifier)
    }

    func validateRequestValues(_ request: HanlinMusicRequest) throws {
        var admission = try HanlinAppleMusicInputAdmission(budget: self)
        // Count the collections before any encoding, Set, trim, or element walk.
        try admission.chargeCollection(request.kinds?.count ?? 0)
        try admission.chargeCollection(request.item == nil ? 0 : 1)
        try admission.chargeCollection(request.items?.count ?? 0)
        for value in [request.term, request.identifier, request.name,
                      request.description, request.authorDisplayName] {
            try admission.chargeString(value)
        }
        try admission.chargeString(request.item?.identifier)
        if let items = request.items {
            for item in items { try admission.chargeString(item.identifier) }
        }
    }

    func validateDecodedCollectionCounts(_ object: [String: Any]) throws {
        var admission = try HanlinAppleMusicInputAdmission(budget: self)
        // NSArray.count does not bridge/copy an entire typed reference array.
        // A wrong element shape still follows the original decoder afterwards.
        if let kinds = object["kinds"] as? NSArray {
            try admission.chargeCollection(kinds.count)
        }
        try admission.chargeCollection(object["item"] == nil ? 0 : 1)
        if let items = object["items"] as? NSArray {
            try admission.chargeCollection(items.count)
        }
    }
}

/// Request-local accounting. Repeated values are charged on every occurrence;
/// subtraction from an admitted remaining count cannot overflow an Int sum.
struct HanlinAppleMusicInputAdmission {
    let budget: HanlinAppleMusicInputBudget
    private(set) var remainingStringUTF8Bytes: Int
    private(set) var remainingCollectionElements: Int

    init(budget: HanlinAppleMusicInputBudget) throws {
        try budget.validate()
        self.budget = budget
        remainingStringUTF8Bytes = budget.maximumTotalStringUTF8Bytes
        remainingCollectionElements = budget.maximumCollectionElements
    }

    mutating func chargeCollection(_ count: Int) throws {
        guard count >= 0, count <= remainingCollectionElements else {
            throw HanlinMusicRequest.invalid("collection_element_limit")
        }
        remainingCollectionElements -= count
    }

    mutating func chargeString(_ value: String?) throws {
        guard let value else { return }
        let count = value.utf8.count
        guard count <= budget.maximumStringUTF8Bytes else {
            throw HanlinMusicRequest.invalid("string_utf8_byte_limit")
        }
        guard count <= remainingStringUTF8Bytes else {
            throw HanlinMusicRequest.invalid("total_string_utf8_byte_limit")
        }
        remainingStringUTF8Bytes -= count
    }
}
