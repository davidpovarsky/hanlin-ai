import Foundation

/// Trusted processing admission for the original screen-capture request.
/// These existing transport/text-work conventions are configurable Swift policy,
/// not native language, capture duration, pixel, frame, or output-memory limits.
/// The policy is deliberately immutable and not Codable.
public struct HanlinAppleScreenCaptureInputBudget: Sendable {
    public let maximumRequestJSONBytes: Int
    public let maximumStringUTF8Bytes: Int
    public let maximumTotalStringUTF8Bytes: Int
    public let maximumCollectionCount: Int

    public static let standard = Self()

    public init(maximumRequestJSONBytes: Int = 64 * 1_048_576,
                maximumStringUTF8Bytes: Int = 1_048_576,
                maximumTotalStringUTF8Bytes: Int = 8 * 1_048_576,
                maximumCollectionCount: Int = 65_536) {
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
        self.maximumCollectionCount = maximumCollectionCount
    }

    /// Admit a known raw request before Data or Foundation JSON parsing.
    /// The earlier generic Tool/Host envelope remains a separate boundary.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinScreenCaptureRequest.invalid("input_json_byte_limit")
        }
    }

    func validate() throws {
        guard maximumRequestJSONBytes > 0, maximumStringUTF8Bytes > 0,
              maximumTotalStringUTF8Bytes > 0, maximumCollectionCount > 0 else {
            throw HanlinScreenCaptureRequest.invalid("invalid_input_budget")
        }
    }

    func validateRequestValues(_ request: HanlinScreenCaptureRequest) throws {
        var admission = try HanlinAppleScreenCaptureInputAdmission(budget: self)
        if let languages = request.recognitionLanguages {
            try admission.validateCollectionCount(languages.count)
        }
        try admission.chargeString(request.previousFrameSHA256)
        try admission.chargeString(request.typeIdentifier)
        try admission.chargeString(request.videoCodec)
        if let languages = request.recognitionLanguages {
            for language in languages { try admission.chargeString(language) }
        }
    }

    /// Only actual Foundation arrays are inspected. Within-budget malformed
    /// scalar/element shapes retain the original JSONDecoder failure.
    /// An oversized array intentionally fails count admission before bridging.
    func validateRawValues(_ object: [String: Any]) throws {
        var admission = try HanlinAppleScreenCaptureInputAdmission(budget: self)
        let languages = object["recognitionLanguages"] as? NSArray
        if let languages { try admission.validateCollectionCount(languages.count) }
        try admission.chargeString(object["previousFrameSHA256"] as? String)
        try admission.chargeString(object["typeIdentifier"] as? String)
        try admission.chargeString(object["videoCodec"] as? String)
        if let languages {
            for value in languages {
                // Do not replace the original decoder's shape/type diagnostics.
                try admission.chargeString(value as? String)
            }
        }
    }
}

/// Request-local accounting charges every occurrence. Subtraction avoids
/// overflow even when a trusted caller supplies Int.max processing budgets.
struct HanlinAppleScreenCaptureInputAdmission {
    let budget: HanlinAppleScreenCaptureInputBudget
    private(set) var remainingStringUTF8Bytes: Int

    init(budget: HanlinAppleScreenCaptureInputBudget) throws {
        try budget.validate()
        self.budget = budget
        remainingStringUTF8Bytes = budget.maximumTotalStringUTF8Bytes
    }

    func validateCollectionCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumCollectionCount else {
            throw HanlinScreenCaptureRequest.invalid("input_collection_limit")
        }
    }

    mutating func chargeString(_ value: String?) throws {
        guard let value else { return }
        try chargeStringByteCount(value.utf8.count)
    }

    mutating func chargeStringByteCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumStringUTF8Bytes else {
            throw HanlinScreenCaptureRequest.invalid("input_string_utf8_byte_limit")
        }
        guard count <= remainingStringUTF8Bytes else {
            throw HanlinScreenCaptureRequest.invalid("input_total_string_utf8_byte_limit")
        }
        remainingStringUTF8Bytes -= count
    }
}
