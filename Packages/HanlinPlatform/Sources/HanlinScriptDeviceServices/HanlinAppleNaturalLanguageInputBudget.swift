import Foundation

/// Trusted input admission for the ORIGINAL NaturalLanguage service. This value
/// is supplied by Swift callers, never decoded from model/request JSON. It does
/// not bound native model memory, output size, execution time or asset downloads.
public struct HanlinAppleNaturalLanguageInputBudget: Sendable {
    public var maximumStringUTF8Bytes: Int
    public var maximumTotalStringUTF8Bytes: Int
    public var maximumGazetteerDataBytes: Int
    public var maximumCollectionElements: Int
    public var maximumRequestJSONBytes: Int

    public static let standard = Self()

    public init(maximumStringUTF8Bytes: Int = 1_048_576,
                maximumTotalStringUTF8Bytes: Int = 8_388_608,
                maximumGazetteerDataBytes: Int = 16_777_216,
                maximumCollectionElements: Int = 65_536,
                maximumRequestJSONBytes: Int = 134_217_728) {
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
        self.maximumGazetteerDataBytes = maximumGazetteerDataBytes
        self.maximumCollectionElements = maximumCollectionElements
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
    }

    public func validate() throws {
        guard maximumStringUTF8Bytes > 0, maximumTotalStringUTF8Bytes > 0,
              maximumGazetteerDataBytes > 0, maximumCollectionElements > 0,
              maximumRequestJSONBytes > 0 else {
            throw Self.invalid("input_policy_must_be_positive")
        }
        _ = try maximumEncodedGazetteerByteCount()
    }

    /// Call BEFORE constructing Data or parsing an outer Tool/Host envelope.
    /// The selected original decoder still applies its own complete validation.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw Self.invalid("input_request_byte_limit_exceeded")
        }
    }

    /// Counts every actual supplied value, including repeated strings and repeated
    /// gazetteers. Dictionary entries and each array element consume the SAME
    /// cumulative collection allowance. Scalars and enum spelling are not arrays.
    func validateInput(_ request: HanlinNaturalLanguageRequest) throws {
        try validate()
        var admission = Admission(budget: self)
        for value in [request.text, request.otherText, request.language,
                      request.modelIdentifier, request.script] {
            if let value { try admission.string(value) }
        }
        if let hints = request.languageHints {
            try admission.elements(hints.count)
            for (language, _) in hints { try admission.string(language) }
        }
        for values in [request.languageConstraints, request.languages, request.scripts] {
            if let values {
                try admission.elements(values.count)
                for value in values { try admission.string(value) }
            }
        }
        if let values = request.schemes { try admission.elements(values.count) }
        if let values = request.options { try admission.elements(values.count) }
        if let values = request.vector { try admission.elements(values.count) }
        if let values = request.gazetteers {
            try admission.elements(values.count)
            for value in values { try admission.gazetteer(value) }
        }
        if let value = request.gazetteer { try admission.gazetteer(value) }
        if let encoded = request.gazetteerDataBase64 {
            // Binary is a SEPARATE allowance. Applying the semantic-string limit
            // here would silently reduce the documented compiled-data allowance.
            try validateEncodedGazetteerByteCount(encoded.utf8.count)
        }
    }

    func decodedGazetteerData(_ encoded: String) throws -> Data {
        try validate()
        try validateEncodedGazetteerByteCount(encoded.utf8.count)
        // Preserve the original Foundation decoder and its strict validity rules.
        guard let data = Data(base64Encoded: encoded), !data.isEmpty else {
            throw Self.invalid("invalid_gazetteer_data")
        }
        // Padded Base64 groups can decode to 1, 2 or 3 bytes: encoded length alone
        // cannot establish the exact decoded boundary.
        guard data.count <= maximumGazetteerDataBytes else {
            throw Self.invalid("input_gazetteer_byte_limit_exceeded")
        }
        return data
    }

    private func validateEncodedGazetteerByteCount(_ count: Int) throws {
        guard count >= 0, count <= (try maximumEncodedGazetteerByteCount()) else {
            throw Self.invalid("input_gazetteer_encoded_byte_limit_exceeded")
        }
    }

    private func maximumEncodedGazetteerByteCount() throws -> Int {
        // ceil(bytes / 3) * 4 without ever evaluating bytes + 2.
        let quotient = maximumGazetteerDataBytes / 3
        let groups = quotient.addingReportingOverflow(maximumGazetteerDataBytes % 3 == 0 ? 0 : 1)
        let encoded = groups.partialValue.multipliedReportingOverflow(by: 4)
        guard maximumGazetteerDataBytes > 0, !groups.overflow, !encoded.overflow else {
            throw Self.invalid("input_policy_encoded_byte_limit_overflow")
        }
        return encoded.partialValue
    }

    private struct Admission {
        let budget: HanlinAppleNaturalLanguageInputBudget
        var stringBytes = 0
        var collectionElements = 0

        mutating func string(_ value: String) throws {
            let count = value.utf8.count
            guard count <= budget.maximumStringUTF8Bytes else {
                throw HanlinAppleNaturalLanguageInputBudget.invalid("input_string_byte_limit_exceeded")
            }
            guard count <= budget.maximumTotalStringUTF8Bytes - stringBytes else {
                throw HanlinAppleNaturalLanguageInputBudget.invalid("input_total_string_byte_limit_exceeded")
            }
            stringBytes += count
        }

        mutating func elements(_ count: Int) throws {
            guard count >= 0, count <= budget.maximumCollectionElements - collectionElements else {
                throw HanlinAppleNaturalLanguageInputBudget.invalid("input_collection_limit_exceeded")
            }
            collectionElements += count
        }

        mutating func gazetteer(_ value: HanlinNaturalLanguageGazetteer) throws {
            if let language = value.language { try string(language) }
            try elements(value.entries.count)
            for (label, forms) in value.entries {
                try string(label)
                try elements(forms.count)
                for form in forms { try string(form) }
            }
        }
    }

    private static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        .invalidRequest("natural_language:\(reason)")
    }
}
