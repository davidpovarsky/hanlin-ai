import Foundation

/// Trusted admission for encoded image inputs and their private snapshots.
/// This policy is not Codable and cannot be granted by request JSON. Native
/// image decoding, Vision inference, masks and output allocations are separate.
public struct HanlinAppleVisionInputBudget: Sendable {
    public let maximumInputByteCount: Int
    public let maximumTotalInputByteCount: Int
    public let maximumRequestOverheadByteCount: Int

    public init(maximumInputByteCount: Int = 67_108_864,
                maximumTotalInputByteCount: Int = 134_217_728,
                maximumRequestOverheadByteCount: Int = 1_048_576) {
        self.maximumInputByteCount = maximumInputByteCount
        self.maximumTotalInputByteCount = maximumTotalInputByteCount
        self.maximumRequestOverheadByteCount = maximumRequestOverheadByteCount
    }

    public static let standard = Self()

    public func validate() throws {
        _ = try maximumRequestByteCount()
    }

    /// A finite transport ceiling for the original primary/comparison pair:
    /// aggregate Base64 expansion, separate-input padding and JSON/options.
    /// This is an admission limit, not a replacement encoder or memory estimate.
    public func maximumRequestByteCount() throws -> Int {
        guard maximumInputByteCount > 0, maximumTotalInputByteCount > 0,
              maximumRequestOverheadByteCount > 0 else {
            throw Self.invalid("positive_input_budget_required")
        }
        let encoded = try Self.encodedByteCount(for: maximumTotalInputByteCount)
        let (bothInputs, paddingOverflow) = encoded.addingReportingOverflow(4)
        let (maximum, overheadOverflow) = bothInputs.addingReportingOverflow(maximumRequestOverheadByteCount)
        guard !paddingOverflow, !overheadOverflow else {
            throw Self.invalid("input_budget_arithmetic_overflow")
        }
        return maximum
    }

    /// Known-family hosts can reuse this exact policy before Data/JSON parsing.
    public func validateWireByteCount(_ count: Int) throws {
        let maximum = try maximumRequestByteCount()
        guard count >= 0, count <= maximum else {
            throw Self.invalid("request_byte_limit_exceeded")
        }
    }

    /// The original Vision Tool admits both image and tracking operations before
    /// selecting their native decoder. Preserve both existing policy ceilings;
    /// the selected decoder still enforces its own stricter family policy.
    public func validateToolEnvelopeWireByteCount(
        _ count: Int, trackingBudget: HanlinAppleVisionTrackingBudget = .standard
    ) throws {
        let maximum = max(try maximumRequestByteCount(), try trackingBudget.requestJSONByteLimit())
        guard count >= 0, count <= maximum else {
            throw Self.invalid("request_byte_limit_exceeded")
        }
    }

    /// Typed requests already own their strings. Admit their encoded lengths
    /// without allocating decoded payloads; Foundation still decodes in prepare.
    func validateInlineSourceValues(primary: String?, comparison: String?) throws {
        let maximum = try maximumRequestByteCount()
        let perInput = min(maximumInputByteCount, maximumTotalInputByteCount)
        var bytes = 0
        for input in [primary, comparison].compactMap({ $0 }) {
            let count = input.utf8.count
            try validateEncodedByteCount(count, maximumDecodedByteCount: perInput)
            guard count <= maximum - bytes else {
                throw Self.invalid("request_byte_limit_exceeded")
            }
            bytes += count
        }
    }

    func validateEncodedByteCount(_ count: Int, maximumDecodedByteCount: Int,
                                  limitReason: String = "input_byte_limit_exceeded") throws {
        guard maximumDecodedByteCount > 0 else {
            throw Self.invalid("total_input_byte_limit_exceeded")
        }
        let maximum = try Self.encodedByteCount(for: maximumDecodedByteCount)
        guard count >= 0, count <= maximum else { throw Self.invalid(limitReason) }
    }

    private static func encodedByteCount(for count: Int) throws -> Int {
        guard count > 0 else { throw Self.invalid("positive_input_budget_required") }
        // Divide before rounding; count + 2 would overflow for large policies.
        let groups = count / 3 + (count % 3 == 0 ? 0 : 1)
        let (encoded, overflow) = groups.multipliedReportingOverflow(by: 4)
        guard !overflow else { throw Self.invalid("input_budget_arithmetic_overflow") }
        return encoded
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        .invalidRequest("vision_" + reason)
    }
}

/// One ledger belongs to one original execute call. Repeated data, URLs and
/// inline payloads count again when actually read; no cross-call state is kept.
struct HanlinAppleVisionInputAdmission {
    let budget: HanlinAppleVisionInputBudget
    private(set) var consumedByteCount = 0

    init(budget: HanlinAppleVisionInputBudget) throws {
        try budget.validate()
        self.budget = budget
    }

    func maximumNextReadByteCount() throws -> Int {
        let remaining = budget.maximumTotalInputByteCount - consumedByteCount
        guard remaining > 0 else {
            throw HanlinAppleVisionInputBudget.invalid("total_input_byte_limit_exceeded")
        }
        return min(budget.maximumInputByteCount, remaining)
    }

    private func validateByteCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumInputByteCount else {
            throw HanlinAppleVisionInputBudget.invalid("input_byte_limit_exceeded")
        }
        guard count <= budget.maximumTotalInputByteCount - consumedByteCount else {
            throw HanlinAppleVisionInputBudget.invalid("total_input_byte_limit_exceeded")
        }
    }

    mutating func recordByteCount(_ count: Int) throws {
        try validateByteCount(count)
        consumedByteCount += count
    }

    /// Check encoded length before allocation, then the actual decoded count
    /// to enforce padding-sensitive bounds. The snapshot records it once.
    func inlineData(_ encoded: String) throws -> Data {
        let maximum = try maximumNextReadByteCount()
        try budget.validateEncodedByteCount(encoded.utf8.count, maximumDecodedByteCount: maximum,
            limitReason: maximum < budget.maximumInputByteCount
                ? "total_input_byte_limit_exceeded" : "input_byte_limit_exceeded")
        guard let data = Data(base64Encoded: encoded), !data.isEmpty else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_vision_image_base64")
        }
        try validateByteCount(data.count)
        return data
    }
}
