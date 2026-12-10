import Foundation
import HanlinPlatformContracts

/// Bridges explicitly declared HanlinJSONValue fields between their original
/// tagged Codable storage representation and ordinary JSON transport. Other
/// fields keep the original DTO's Codable behavior. This is not a JSON parser,
/// a replacement value codec, a grant, or a new response model.
public enum HanlinAppleJSONValueTransport {
    public enum PathComponent: Hashable, Sendable {
        case key(String)
        case elements
        /// Preserves an explicit null for the original optional DTO field.
        case optionalElements
    }

    public enum Error: Swift.Error, Equatable, Sendable {
        case emptyOrOverlappingPath
        case expectedObject
        case expectedArray
    }

    public static func encode<Value: Encodable>(
        _ value: Value, valuePaths: [[PathComponent]]
    ) throws -> Data {
        try canonicalData(fromCodableJSON: encodedDTOData(value), valuePaths: valuePaths)
    }

    /// Original Host DTO encoder, shared with the native-result projection so
    /// focused tests execute the production formatter rather than a copied one.
    public static func encodedDTOData<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            guard date.timeIntervalSinceReferenceDate.isFinite else {
                throw EncodingError.invalidValue(date, .init(codingPath: encoder.codingPath,
                    debugDescription: "A transported date must be finite"))
            }
            // Foundation's fractional ISO style emits milliseconds. Read the
            // native calendar component instead, retaining the represented
            // submillisecond Date value within the original temporal parser's
            // nine-digit boundary. This does not add precision to native Date.
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let nanoseconds = calendar.component(.nanosecond, from: date)
            let base = Date.ISO8601FormatStyle(timeZoneSeparator: .colon,
                includingFractionalSeconds: false).format(date)
            let text = nanoseconds == 0 ? base : String(base.dropLast()) + "." + String(format: "%09d", nanoseconds) + "Z"
            var container = encoder.singleValueContainer()
            try container.encode(text)
        }
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    public static func decode<Value: Decodable>(
        _ type: Value.Type, from data: Data, valuePaths: [[PathComponent]]
    ) throws -> Value {
        try decodedDTOData(type, from: codableData(fromCanonicalJSON: data, valuePaths: valuePaths))
    }

    /// Matches the production formatter for original DTOs and request routes.
    /// The existing temporal parser retains fractional values; the original
    /// ISO decoder remains the compatibility fallback for earlier inputs.
    public static func decodedDTOData<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = HanlinComposerTemporalValue.dateTime(text) { return date }
            let legacy = JSONDecoder()
            legacy.dateDecodingStrategy = .iso8601
            return try legacy.decode(Date.self, from: JSONEncoder().encode(text))
        }
        return try decoder.decode(type, from: data)
    }

    /// The same formatter used by encode(_:valuePaths:), exposed for a Host
    /// which already has its original DTO's encoded bytes. Field paths are
    /// declarations supplied by trusted code, never inferred from payloads.
    public static func canonicalData(
        fromCodableJSON data: Data, valuePaths: [[PathComponent]]
    ) throws -> Data {
        try transform(data, valuePaths: valuePaths) { tagged in
            try JSONDecoder().decode(HanlinJSONValue.self, from: tagged.canonicalJSONData(limits: .unbounded))
        }
    }

    public static func codableData(
        fromCanonicalJSON data: Data, valuePaths: [[PathComponent]]
    ) throws -> Data {
        try transform(data, valuePaths: valuePaths) { plain in
            try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(plain), limits: .unbounded)
        }
    }

    private static func transform(
        _ data: Data, valuePaths: [[PathComponent]], leaf: (HanlinJSONValue) throws -> HanlinJSONValue
    ) throws -> Data {
        for (index, path) in valuePaths.enumerated() {
            guard !path.isEmpty else { throw Error.emptyOrOverlappingPath }
            for other in valuePaths.prefix(index) {
                let common = min(path.count, other.count)
                // Object lookup below uses exact UTF-8 keys. Canonically
                // equivalent spellings can identify distinct JSON members.
                guard !path.prefix(common).elementsEqual(other.prefix(common), by: { left, right in
                    if case .key(let leftKey) = left, case .key(let rightKey) = right {
                        return leftKey.utf8.elementsEqual(rightKey.utf8)
                    }
                    // Both steps target every non-null array element;
                    // optionality changes null handling, not path overlap.
                    switch (left, right) {
                    case (.elements, .optionalElements), (.optionalElements, .elements):
                        return true
                    default:
                        return left == right
                    }
                }) else {
                    throw Error.emptyOrOverlappingPath
                }
            }
        }
        var value = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        for path in valuePaths { value = try replacing(value, path: path[...], leaf: leaf) }
        return try value.canonicalJSONData(limits: .unbounded)
    }

    private static func replacing(
        _ value: HanlinJSONValue, path: ArraySlice<PathComponent>,
        leaf: (HanlinJSONValue) throws -> HanlinJSONValue
    ) throws -> HanlinJSONValue {
        guard let component = path.first else { return try leaf(value) }
        switch component {
        case .key(let key):
            guard case .object(var fields) = value else { throw Error.expectedObject }
            // Optional DTO fields may be omitted. The original Decodable, not
            // this projection, still enforces its own required properties.
            guard let child = fields[key] else { return value }
            fields[key] = try replacing(child, path: path.dropFirst(), leaf: leaf)
            return .object(fields)
        case .elements, .optionalElements:
            // Only an explicitly declared optional array may retain null.
            // Required arrays and malformed array elements remain strict.
            if case .optionalElements = component, case .null = value { return value }
            guard case .array(let values) = value else { throw Error.expectedArray }
            return .array(try values.map { try replacing($0, path: path.dropFirst(), leaf: leaf) })
        }
    }
}
