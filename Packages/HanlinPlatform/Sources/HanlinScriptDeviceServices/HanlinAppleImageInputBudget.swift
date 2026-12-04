import Foundation

/// Trusted admission for encoded image inputs, not a pixel or process-memory budget.
/// This policy is deliberately not Codable and cannot be supplied by model JSON.
public struct HanlinAppleImageInputBudget: Sendable {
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
        guard maximumInputByteCount > 0, maximumTotalInputByteCount > 0,
              maximumRequestOverheadByteCount > 0 else {
            throw HanlinImageOperationRequest.invalid("positive_input_budget_required")
        }
        _ = try maximumRequestByteCount()
    }

    /// Base64 expansion of the aggregate input allowance plus JSON/option overhead.
    /// Reject an unrepresentable trusted policy instead of wrapping or disabling it.
    public func maximumRequestByteCount() throws -> Int {
        guard maximumInputByteCount > 0, maximumTotalInputByteCount > 0,
              maximumRequestOverheadByteCount > 0 else {
            throw HanlinImageOperationRequest.invalid("positive_input_budget_required")
        }
        let encoded = try Self.encodedByteCount(for: maximumTotalInputByteCount)
        let (maximum, overflow) = encoded.addingReportingOverflow(maximumRequestOverheadByteCount)
        guard !overflow else { throw HanlinImageOperationRequest.invalid("input_budget_arithmetic_overflow") }
        return maximum
    }

    public func validateWireByteCount(_ count: Int) throws {
        let maximum = try maximumRequestByteCount()
        guard count >= 0, count <= maximum else {
            throw HanlinImageOperationRequest.invalid("request_byte_limit_exceeded")
        }
    }

    func validateEncodedByteCount(_ count: Int, maximumDecodedByteCount: Int,
                                  limitReason: String = "input_byte_limit_exceeded") throws {
        guard maximumDecodedByteCount > 0 else {
            throw HanlinImageOperationRequest.invalid("total_input_byte_limit_exceeded")
        }
        let maximum = try Self.encodedByteCount(for: maximumDecodedByteCount)
        guard count >= 0, count <= maximum else {
            throw HanlinImageOperationRequest.invalid(limitReason)
        }
    }

    private static func encodedByteCount(for count: Int) throws -> Int {
        guard count > 0 else { throw HanlinImageOperationRequest.invalid("positive_input_budget_required") }
        // Dividing before rounding avoids count + 2 overflow.
        let groups = count / 3 + (count % 3 == 0 ? 0 : 1)
        let (encoded, overflow) = groups.multipliedReportingOverflow(by: 4)
        guard !overflow else { throw HanlinImageOperationRequest.invalid("input_budget_arithmetic_overflow") }
        return encoded
    }

    /// A typed Swift request already owns its strings. Bound their aggregate
    /// before the original Codable validation allocates its JSON representation.
    /// The exact serialized request is checked separately; this is a lower bound,
    /// not a replacement encoder or a claim about Foundation's allocations.
    func validateSourceValues(_ request: HanlinImageOperationRequest) throws {
        let maximum = try maximumRequestByteCount()
        let perInput = min(maximumInputByteCount, maximumTotalInputByteCount)
        var sourceByteCount = 0
        func add(_ count: Int) throws {
            guard count >= 0, count <= maximum - sourceByteCount else {
                throw HanlinImageOperationRequest.invalid("request_byte_limit_exceeded")
            }
            sourceByteCount += count
        }
        func text(_ value: String?) throws {
            if let value { try add(value.utf8.count) }
        }
        func encoded(_ value: String?) throws {
            if let value {
                try validateEncodedByteCount(value.utf8.count, maximumDecodedByteCount: perInput)
                try add(value.utf8.count)
            }
        }
        try encoded(request.imageBase64)
        try text(request.message)
        try text(request.encoding?.typeIdentifier)
        try text(request.metadata?.imageDescription)
        try text(request.metadata?.artist)
        try text(request.metadata?.copyright)
        try text(request.metadata?.dateTimeOriginal)
        try text(request.metadata?.userComment)
        if let edits = request.edits {
            try add(edits.count)
            for edit in edits {
                try encoded(edit.overlayImageBase64)
                try text(edit.text)
                try text(edit.fontName)
                if let points = edit.points { try add(points.count) }
            }
        }
    }
}

/// Call-local accounting. The service starts a fresh ledger for actual reads;
/// request validation uses a separate ledger for its known inline payloads.
struct HanlinAppleImageInputAdmission {
    let budget: HanlinAppleImageInputBudget
    private(set) var consumedByteCount = 0

    init(budget: HanlinAppleImageInputBudget) throws {
        try budget.validate()
        self.budget = budget
    }

    func maximumNextReadByteCount() throws -> Int {
        let remaining = budget.maximumTotalInputByteCount - consumedByteCount
        guard remaining > 0 else {
            throw HanlinImageOperationRequest.invalid("total_input_byte_limit_exceeded")
        }
        return min(budget.maximumInputByteCount, remaining)
    }

    func validateEncodedByteCount(_ count: Int) throws {
        let maximum = try maximumNextReadByteCount()
        try budget.validateEncodedByteCount(count, maximumDecodedByteCount: maximum,
            limitReason: maximum < budget.maximumInputByteCount
                ? "total_input_byte_limit_exceeded" : "input_byte_limit_exceeded")
    }

    private func validateByteCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumInputByteCount else {
            throw HanlinImageOperationRequest.invalid("input_byte_limit_exceeded")
        }
        let remaining = budget.maximumTotalInputByteCount - consumedByteCount
        guard count <= remaining else {
            throw HanlinImageOperationRequest.invalid("total_input_byte_limit_exceeded")
        }
    }

    mutating func recordByteCount(_ count: Int) throws {
        try validateByteCount(count)
        consumedByteCount += count
    }

    /// Foundation remains the only Base64 decoder. Length admission precedes
    /// allocation; actual decoded bytes enforce padding-sensitive boundaries.
    mutating func decodeInline(_ encoded: String, invalidReason: String) throws -> Data {
        let data = try inlineData(encoded, invalidReason: invalidReason)
        try recordByteCount(data.count)
        return data
    }

    /// Runtime admission records the bytes only after the original snapshot is
    /// acquired. This check still precedes inline allocation when earlier reads
    /// have reduced the remaining aggregate allowance.
    func inlineData(_ encoded: String, invalidReason: String) throws -> Data {
        try validateEncodedByteCount(encoded.utf8.count)
        guard let data = Data(base64Encoded: encoded), !data.isEmpty else {
            throw HanlinImageOperationRequest.invalid(invalidReason)
        }
        try validateByteCount(data.count)
        return data
    }
}
