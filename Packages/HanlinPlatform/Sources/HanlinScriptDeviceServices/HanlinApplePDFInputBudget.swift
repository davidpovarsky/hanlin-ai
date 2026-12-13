import Foundation

/// Trusted bounds for encoded PDF/image inputs and their private snapshots.
/// This policy is not Codable and cannot be granted by request JSON. It does
/// not bound PDFKit's decoded pages, rendering allocations, or output bytes.
public struct HanlinApplePDFInputBudget: Sendable {
    public let maximumInputByteCount: Int
    public let maximumTotalInputByteCount: Int
    public let maximumInputCount: Int
    public let maximumRequestOverheadByteCount: Int

    public init(maximumInputByteCount: Int = 134_217_728,
                maximumTotalInputByteCount: Int = 268_435_456,
                maximumInputCount: Int = 64,
                maximumRequestOverheadByteCount: Int = 1_048_576) {
        self.maximumInputByteCount = maximumInputByteCount
        self.maximumTotalInputByteCount = maximumTotalInputByteCount
        self.maximumInputCount = maximumInputCount
        self.maximumRequestOverheadByteCount = maximumRequestOverheadByteCount
    }

    public static let standard = Self()

    public func validate() throws {
        _ = try maximumRequestByteCount()
    }

    /// A finite transport ceiling: aggregate Base64 expansion, bounded extra
    /// padding for separate inputs, and JSON/options overhead. This is a wire
    /// limit, not a replacement encoder or an allocation estimate.
    public func maximumRequestByteCount() throws -> Int {
        guard maximumInputByteCount > 0, maximumTotalInputByteCount > 0,
              maximumInputCount > 0, maximumRequestOverheadByteCount > 0 else {
            throw Self.invalid("positive_input_budget_required")
        }
        let encoded = try Self.encodedByteCount(for: maximumTotalInputByteCount)
        let (padding, paddingOverflow) = (maximumInputCount - 1).multipliedReportingOverflow(by: 4)
        let (allInputs, inputOverflow) = encoded.addingReportingOverflow(padding)
        let (maximum, overheadOverflow) = allInputs.addingReportingOverflow(maximumRequestOverheadByteCount)
        guard !paddingOverflow, !inputOverflow, !overheadOverflow else {
            throw Self.invalid("input_budget_arithmetic_overflow")
        }
        return maximum
    }

    /// Hosts may call this before their original Data/JSON conversion. The
    /// typed request decoder performs the same check before its conversion.
    public func validateWireByteCount(_ count: Int) throws {
        let maximum = try maximumRequestByteCount()
        guard count >= 0, count <= maximum else {
            throw Self.invalid("request_byte_limit_exceeded")
        }
    }

    func validateInputCount(_ count: Int) throws {
        guard count > 0, count <= maximumInputCount else {
            throw Self.invalid("input_count_limit_exceeded")
        }
    }

    /// Typed callers already own their strings. Check their count, per-input
    /// encoded length and aggregate source length without decoding or retaining
    /// another array of payloads. Native decoding remains in the service.
    func validateInlineSourceValues(_ inputs: [String]) throws {
        let maximum = try maximumRequestByteCount()
        let perInput = min(maximumInputByteCount, maximumTotalInputByteCount)
        var bytes = 0
        for input in inputs {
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
        .invalidRequest("pdf_" + reason)
    }
}

/// A fresh call-local ledger counts every actual read, including repeated URLs
/// or repeated inline payloads. Only original ResourceAccess creates snapshots.
struct HanlinApplePDFInputAdmission {
    let budget: HanlinApplePDFInputBudget
    private(set) var consumedByteCount = 0

    init(budget: HanlinApplePDFInputBudget) throws {
        try budget.validate()
        self.budget = budget
    }

    func maximumNextReadByteCount() throws -> Int {
        let remaining = budget.maximumTotalInputByteCount - consumedByteCount
        guard remaining > 0 else {
            throw HanlinApplePDFInputBudget.invalid("total_input_byte_limit_exceeded")
        }
        return min(budget.maximumInputByteCount, remaining)
    }

    private func validateByteCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumInputByteCount else {
            throw HanlinApplePDFInputBudget.invalid("input_byte_limit_exceeded")
        }
        guard count <= budget.maximumTotalInputByteCount - consumedByteCount else {
            throw HanlinApplePDFInputBudget.invalid("total_input_byte_limit_exceeded")
        }
    }

    mutating func recordByteCount(_ count: Int) throws {
        try validateByteCount(count)
        consumedByteCount += count
    }

    /// Check length before allocating. Foundation is still the only Base64
    /// decoder, and the actual decoded size enforces padding-sensitive limits.
    /// The service records these bytes once, after acquiring its snapshot.
    func inlineData(_ encoded: String) throws -> Data {
        let maximum = try maximumNextReadByteCount()
        try budget.validateEncodedByteCount(encoded.utf8.count, maximumDecodedByteCount: maximum,
            limitReason: maximum < budget.maximumInputByteCount
                ? "total_input_byte_limit_exceeded" : "input_byte_limit_exceeded")
        guard let data = Data(base64Encoded: encoded), !data.isEmpty else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_pdf_input_base64")
        }
        try validateByteCount(data.count)
        return data
    }
}
