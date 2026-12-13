import Foundation

/// Trusted Host admission for encoded media and actual snapshot bytes.
/// These are configurable Hanlin policy values, not Apple format limits.
/// The policy is not Codable and cannot be supplied by request JSON.
public struct HanlinAppleMediaInputBudget: Sendable {
    public let maximumInlineInputByteCount: Int
    public let maximumTotalInlineInputByteCount: Int
    public let maximumFileInputByteCount: Int
    public let maximumTotalSnapshotByteCount: Int
    public let maximumInputCount: Int
    public let maximumRequestOverheadByteCount: Int

    public init(maximumInlineInputByteCount: Int = 67_108_864,
                maximumTotalInlineInputByteCount: Int = 134_217_728,
                maximumFileInputByteCount: Int = 2_147_483_648,
                maximumTotalSnapshotByteCount: Int = 4_294_967_296,
                maximumInputCount: Int = 64,
                maximumRequestOverheadByteCount: Int = 1_048_576) {
        self.maximumInlineInputByteCount = maximumInlineInputByteCount
        self.maximumTotalInlineInputByteCount = maximumTotalInlineInputByteCount
        self.maximumFileInputByteCount = maximumFileInputByteCount
        self.maximumTotalSnapshotByteCount = maximumTotalSnapshotByteCount
        self.maximumInputCount = maximumInputCount
        self.maximumRequestOverheadByteCount = maximumRequestOverheadByteCount
    }

    public static let standard = Self()

    public func validate() throws {
        guard maximumInlineInputByteCount > 0, maximumTotalInlineInputByteCount > 0,
              maximumFileInputByteCount > 0, maximumTotalSnapshotByteCount > 0,
              maximumInputCount > 0, maximumRequestOverheadByteCount > 0 else {
            throw HanlinMediaRequest.invalid("positive_input_budget_required")
        }
        _ = try maximumRequestByteCount()
    }

    /// Aggregate Base64 expansion, individual-input padding and request options.
    /// This is a UTF-8 wire ceiling; unusually verbose JSON escaping also counts.
    public func maximumRequestByteCount() throws -> Int {
        guard maximumInlineInputByteCount > 0, maximumTotalInlineInputByteCount > 0,
              maximumFileInputByteCount > 0, maximumTotalSnapshotByteCount > 0,
              maximumInputCount > 0, maximumRequestOverheadByteCount > 0 else {
            throw HanlinMediaRequest.invalid("positive_input_budget_required")
        }
        let encoded = try maximumInlineEncodedByteCount()
        let (maximum, overflow) = encoded.addingReportingOverflow(maximumRequestOverheadByteCount)
        guard !overflow else { throw HanlinMediaRequest.invalid("input_budget_arithmetic_overflow") }
        return maximum
    }

    /// Shared pre-Data admission for original Host/Tool consumers in other modules.
    public func validateWireByteCount(_ count: Int, externalInputs: Bool) throws {
        try validate()
        let maximum: Int
        if externalInputs { maximum = maximumRequestOverheadByteCount }
        else { maximum = try maximumRequestByteCount() }
        guard count >= 0, count <= maximum else {
            throw HanlinMediaRequest.invalid("request_byte_limit_exceeded")
        }
    }

    func validateInputCount(_ count: Int) throws {
        guard count > 0 else { throw HanlinMediaRequest.invalid("invalid_input_count") }
        guard count <= maximumInputCount else { throw HanlinMediaRequest.invalid("input_count_limit_exceeded") }
    }

    private func maximumInlineEncodedByteCount() throws -> Int {
        let total = min(maximumTotalInlineInputByteCount, maximumTotalSnapshotByteCount)
        let encoded = try Self.encodedByteCount(for: total)
        // Individual short inputs can need more padding than one combined input.
        let (padding, paddingOverflow) = (maximumInputCount - 1).multipliedReportingOverflow(by: 4)
        let (maximum, sumOverflow) = encoded.addingReportingOverflow(padding)
        guard !paddingOverflow, !sumOverflow else {
            throw HanlinMediaRequest.invalid("input_budget_arithmetic_overflow")
        }
        return maximum
    }

    static func encodedByteCount(for count: Int) throws -> Int {
        guard count >= 0 else { throw HanlinMediaRequest.invalid("positive_input_budget_required") }
        let groups = count / 3 + (count % 3 == 0 ? 0 : 1)
        let (encoded, overflow) = groups.multipliedReportingOverflow(by: 4)
        guard !overflow else { throw HanlinMediaRequest.invalid("input_budget_arithmetic_overflow") }
        return encoded
    }

    /// Bounds a typed request's already-owned source values before its original
    /// Codable field validation allocates JSON. Counts are a lower bound on that
    /// encoding; exact serialized options/overhead are checked separately.
    func validateSourceValues(_ request: HanlinMediaRequest) throws -> Int {
        var overhead = 0
        func add(_ count: Int) throws {
            guard count >= 0, count <= maximumRequestOverheadByteCount - overhead else {
                throw HanlinMediaRequest.invalid("request_overhead_byte_limit_exceeded")
            }
            overhead += count
        }
        func text(_ value: String?) throws { if let value { try add(value.utf8.count) } }
        func texts(_ values: [String]?) throws {
            if let values {
                try add(values.count)
                for value in values { try text(value) }
            }
        }
        func time(_ value: HanlinMediaTimeInput?) throws { try text(value?.value) }
        func range(_ value: HanlinMediaTimeRangeInput?) throws {
            try time(value?.start); try time(value?.duration)
        }
        try text(request.operation.rawValue)
        try text(request.presetName); try text(request.fileType); try text(request.fileLengthLimitBytes)
        try texts(request.mediaTypes); try texts(request.metadataFormats)
        try texts(request.metadataIdentifiers); try texts(request.preferredLanguages)
        if let values = request.trackIDs { try add(values.count) }
        try range(request.timeRange)
        try time(request.toleranceBefore); try time(request.toleranceAfter); try time(request.frameDuration)
        if let values = request.times {
            try add(values.count)
            for value in values { try time(value) }
        }
        if let values = request.metadata {
            try add(values.count)
            for value in values {
                try text(value.identifier); try text(value.stringValue); try text(value.dateValue)
                try text(value.dataBase64); try text(value.extendedLanguageTag)
                try text(value.localeIdentifier); try text(value.dataType)
            }
        }
        if let values = request.clips {
            try add(values.count)
            for value in values {
                try range(value.sourceRange); try time(value.targetStart); try time(value.targetDuration)
                try texts(value.mediaTypes)
                if let tracks = value.trackIDs { try add(tracks.count) }
            }
        }

        var inlineEncoded = 0
        if let values = request.inputBase64 {
            try validateInputCount(values.count)
            let maximumTotal = try maximumInlineEncodedByteCount()
            let maximumOne = try Self.encodedByteCount(for:
                min(maximumInlineInputByteCount, min(maximumTotalInlineInputByteCount, maximumTotalSnapshotByteCount)))
            for value in values {
                let count = value.utf8.count
                guard count <= maximumOne else { throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded") }
                guard count <= maximumTotal - inlineEncoded else {
                    throw HanlinMediaRequest.invalid("total_inline_input_byte_limit_exceeded")
                }
                inlineEncoded += count
            }
        }
        return inlineEncoded
    }

    func validateSerializedRequestByteCount(_ count: Int, inlineEncodedByteCount: Int) throws {
        try validateWireByteCount(count, externalInputs: false)
        guard inlineEncodedByteCount >= 0, count >= inlineEncodedByteCount,
              count - inlineEncodedByteCount <= maximumRequestOverheadByteCount else {
            throw HanlinMediaRequest.invalid("request_overhead_byte_limit_exceeded")
        }
    }
}

/// Call-local accounting, never a file store or authority registry. Validation
/// uses a separate ledger for known inline bytes. Runtime records only acquired
/// snapshot lengths, charging repeated sources and mixed data/file reads.
struct HanlinAppleMediaInputAdmission {
    enum SourceKind: Equatable, Sendable { case inline, file }
    let budget: HanlinAppleMediaInputBudget
    private(set) var inlineByteCount = 0
    private(set) var snapshotByteCount = 0
    private(set) var inputCount = 0

    init(budget: HanlinAppleMediaInputBudget) throws {
        try budget.validate()
        self.budget = budget
    }

    func maximumNextReadByteCount(for kind: SourceKind) throws -> Int {
        guard inputCount < budget.maximumInputCount else {
            throw HanlinMediaRequest.invalid("input_count_limit_exceeded")
        }
        let remaining = budget.maximumTotalSnapshotByteCount - snapshotByteCount
        switch kind {
        case .inline:
            return min(budget.maximumInlineInputByteCount,
                min(budget.maximumTotalInlineInputByteCount - inlineByteCount, remaining))
        case .file:
            return min(budget.maximumFileInputByteCount, remaining)
        }
    }

    func validateByteCount(_ count: Int, kind: SourceKind) throws {
        guard count >= 0 else { throw HanlinMediaRequest.invalid("invalid_snapshot_byte_count") }
        _ = try maximumNextReadByteCount(for: kind)
        switch kind {
        case .inline:
            guard count <= budget.maximumInlineInputByteCount else {
                throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")
            }
            guard count <= budget.maximumTotalInlineInputByteCount - inlineByteCount else {
                throw HanlinMediaRequest.invalid("total_inline_input_byte_limit_exceeded")
            }
        case .file:
            guard count <= budget.maximumFileInputByteCount else {
                throw HanlinMediaRequest.invalid("file_input_byte_limit_exceeded")
            }
        }
        guard count <= budget.maximumTotalSnapshotByteCount - snapshotByteCount else {
            throw HanlinMediaRequest.invalid("total_snapshot_byte_limit_exceeded")
        }
    }

    mutating func recordByteCount(_ count: Int, kind: SourceKind) throws {
        try validateByteCount(count, kind: kind)
        snapshotByteCount += count
        if kind == .inline { inlineByteCount += count }
        inputCount += 1
    }

    /// Foundation is the only Base64 decoder. Pre-allocation encoded length and
    /// the actual decoded byte count both enforce padding-sensitive boundaries.
    func inlineData(_ encoded: String) throws -> Data {
        let remaining = try maximumNextReadByteCount(for: .inline)
        let maximum = try HanlinAppleMediaInputBudget.encodedByteCount(for: remaining)
        guard encoded.utf8.count <= maximum else {
            throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")
        }
        guard let data = Data(base64Encoded: encoded), !data.isEmpty else {
            throw HanlinMediaRequest.invalid("invalid_input_base64")
        }
        try validateByteCount(data.count, kind: .inline)
        return data
    }

    mutating func decodeInline(_ encoded: String) throws {
        let data = try inlineData(encoded)
        try recordByteCount(data.count, kind: .inline)
    }
}
